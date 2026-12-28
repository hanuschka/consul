require "base64"
require "json"
require "timeout"

# The press graphics of the tab „Presse & Veröffentlichung“, drawn from the
# saved press figures (Press::Content) in the look of the project page
# (Press::Look): four squares for social media and the infographic for press
# and Amtsblatt, also in greyscale for black-and-white print.
#
#   ergebnis    headline, thanks and up to three figures
#   kennzahl    the first figure, large, on the primary colour
#   teilnahme   the participants of the selected phases with their period
#               ("Teilnahmen" when several phases count, see
#               Press::Content#participations?)
#   weiter      „So geht es weiter“, large
#   infografik  headline, thanks and up to four figures (1920 × 1080 at scale 2)
#
# The graphics show what the admin saved, never the evaluation's unsaved
# suggestion: without a save there is no figure (no_figures) and no next step
# (no_next_steps); only teilnahme reads the evaluation's participant count.
#
# Each graphic is a self-contained HTML page (CSS, Fira Sans and images
# inlined) screenshotted by Grover. A script in the page shrinks every text in
# 2 px steps from its start to its minimum size, then marks the page ready;
# a text that still does not fit is reported (Overflow) instead of being cut.
class Press::Graphics
  VARIANTS = {
    "ergebnis" => [1080, 1080, 1], "kennzahl" => [1080, 1080, 1], "teilnahme" => [1080, 1080, 1],
    "weiter" => [1080, 1080, 1], "infografik" => [1920, 1080, 2], "infografik_grau" => [1920, 1080, 2]
  }.freeze
  SOCIAL = %w[ergebnis kennzahl teilnahme weiter].freeze
  PRESS = %w[infografik infografik_grau].freeze

  STEMS = {
    "ergebnis" => "ergebnis", "kennzahl" => "kennzahl", "teilnahme" => "teilnahme",
    "weiter" => "so-geht-es-weiter", "infografik" => "infografik", "infografik_grau" => "infografik-graustufen"
  }.freeze

  REASONS = {
    "ergebnis" => "no_figures", "kennzahl" => "no_figures", "infografik" => "no_figures",
    "infografik_grau" => "no_figures", "teilnahme" => "no_participants", "weiter" => "no_next_steps"
  }.freeze

  FIGURES = 3
  PRESS_FIGURES = ProjektPressSetting::MAX_FIGURES
  MONTHS = %w[Januar Februar März April Mai Juni Juli August September Oktober November Dezember].freeze
  TEMPLATE = "adm/projekts/projekts/press/graphic".freeze
  LAYOUT = "press_graphic".freeze
  SCOPE = "adm.projekts.projekts.press".freeze
  # The parts of the teilnahme graphic come from the evaluation, not from a
  # field of the content form.
  PARTICIPATION_FIELDS = %w[count unit period].freeze

  # Deadlines, so that a page or a Chrome that hangs never holds the request:
  # the page marks itself ready after 8 s at the latest (layout script), the
  # overflow check gives up after READY_DEADLINE, Puppeteer's launch,
  # navigation, selector wait and screenshot each after READY_TIMEOUT (ms),
  # and Ruby stops the renderer after RENDER_DEADLINE (s) whatever happens.
  READY_DEADLINE = 15_000
  READY_TIMEOUT = 20_000
  RENDER_DEADLINE = 30
  # How long a stopped renderer may take to wind down, in s.
  STOP_GRACE = 5
  READY_SELECTOR = "html[data-ready='true']".freeze
  OVERFLOW_PREFIX = "press-overflow:".freeze
  # Runs before the screenshot: waits for the fitting script and fails with
  # the overflowing fields, which Grover raises as Grover::JavaScript::Error.
  # Any other rejection (an error in the fitting, the deadline) ends up as
  # RendererUnavailable.
  OVERFLOW_CHECK = <<~JS.squish.freeze
    Promise.race([
      new Promise((resolve, reject) => {
        const root = document.documentElement;
        const done = () => {
          if (root.dataset.error) { reject(new Error("press-render-error: " + root.dataset.error)); return; }
          const overflow = root.dataset.overflow;
          overflow ? reject(new Error("#{OVERFLOW_PREFIX}" + overflow)) : resolve(true);
        };
        if (root.dataset.ready === "true") { done(); return; }
        new MutationObserver(() => { if (root.dataset.ready === "true") done(); })
          .observe(root, { attributes: true, attributeFilter: ["data-ready"] });
      }),
      new Promise((resolve, reject) => {
        setTimeout(() => reject(new Error("press-timeout")), #{READY_DEADLINE});
      })
    ])
  JS
  # Everything the renderer can fail with besides a JavaScript error: Grover's
  # own errors, a garbled worker answer, a failing process call, our deadline.
  RENDERER_ERRORS = [
    Grover::Error, JSON::ParserError, JSON::GeneratorError, SystemCallError, IOError, Timeout::Error
  ].freeze

  class Error < StandardError; end

  class Unavailable < Error
    attr_reader :reason

    def initialize(reason)
      @reason = reason
      super("graphic unavailable: #{reason}")
    end
  end

  class Overflow < Error
    attr_reader :fields

    def initialize(fields)
      @fields = fields
      super("text overflows: #{fields.join(', ')}")
    end
  end

  # timeout: a deadline or a Puppeteer timeout, which means Chrome hangs and
  # asking it again would wait out the next deadline (Press::Package stops then).
  class RendererUnavailable < Error
    attr_reader :timeout

    def initialize(message = nil, timeout: false)
      @timeout = timeout
      super(message)
    end

    def timeout? = @timeout
  end

  def initialize(projekt, content:, look: nil)
    @projekt = projekt
    @content = content
    @look = look
  end

  # { "variant", "available", "reason" }; reason nil when available.
  def entry(variant)
    check_variant!(variant)
    available = !data(variant).nil?

    { "variant" => variant, "available" => available, "reason" => available ? nil : REASONS.fetch(variant) }
  end

  def entries(variants)
    variants.map { |variant| entry(variant) }
  end

  # The PNG bytes. Raises Unavailable (without starting Chrome), Overflow
  # (with the fields that do not fit) or RendererUnavailable (Chrome missing,
  # a JavaScript error, a timeout, no PNG).
  def png(variant)
    check_variant!(variant)
    raise Unavailable, REASONS.fetch(variant) if data(variant).nil?

    bytes = render(Grover.new(page_html(variant), **grover_options(variant)))
    raise RendererUnavailable, "no PNG from the renderer" unless bytes.is_a?(String) && bytes.b.start_with?("\x89PNG".b)

    bytes
  rescue Grover::JavaScript::Error => e
    fields = overflow_fields(e.message)
    raise Overflow, fields if fields

    raise renderer_unavailable(e, variant)
  rescue *RENDERER_ERRORS => e
    raise renderer_unavailable(e, variant)
  end

  # The page Grover screenshots.
  def html(variant)
    check_variant!(variant)
    width, height, = VARIANTS.fetch(variant)

    # The graphics are German whatever the admin's locale.
    I18n.with_locale(:de) do
      ApplicationController.render(
        template: TEMPLATE, layout: LAYOUT, formats: [:html],
        locals: {
          variant: variant, layout_name: layout_of(variant), width: width, height: height,
          data: data(variant), title: title, org_name: org_name, look: look.to_h, palette: look.palette
        }
      )
    end
  end

  def filename(variant)
    check_variant!(variant)
    "#{STEMS.fetch(variant)}-#{slug}-#{Date.current.iso8601}.png"
  end

  def slug
    [@projekt.page&.slug, @projekt.name, @projekt.page&.title].each do |candidate|
      value = candidate.to_s.parameterize
      return value if value.present?
    end

    "projekt-#{@projekt.id}"
  end

  def title
    self.class.title_for(@projekt)
  end

  def self.title_for(projekt)
    projekt.page&.title.presence || projekt.name.to_s
  end

  # Caption and credit of the press graphics (plain text, escaped where shown).
  def caption
    "Ergebnisse der Beteiligung „#{title}“ (Grafik)."
  end

  # nil without an instance name: the tab then shows no credit line.
  def credit
    "Grafik: #{org_name}" if org_name.present?
  end

  # The instance's name, set small at the foot of every graphic.
  def org_name
    Setting["org_name"].to_s.strip
  end

  # What the graphic shows, or nil without the saved content it needs.
  def data(variant)
    case layout_of(variant)
    when "ergebnis" then figures_data(FIGURES)
    when "kennzahl" then kennzahl_data
    when "teilnahme" then teilnahme_data
    when "weiter" then weiter_data
    when "infografik" then figures_data(PRESS_FIGURES)
    end
  end

  # The fixed German copy of the graphics, as the evaluation's suggestion.
  def self.default_headline
    I18n.t("#{SCOPE}.prefill.headline", locale: :de)
  end

  # The German labels of the content form for the fields an Overflow reports
  # (the parts of the teilnahme graphic are named „Teilnahme“).
  def self.field_labels(fields, locale: I18n.locale)
    fields.map do |field|
      if PARTICIPATION_FIELDS.include?(field)
        I18n.t("#{SCOPE}.graphics.variants.teilnahme", locale: locale)
      else
        I18n.t("#{SCOPE}.content.fields.#{field}", default: field, locale: locale)
      end
    end.uniq.join(", ")
  end

  def self.german_period(from, to)
    return german_date(to) if from == to
    return "#{from.day}. bis #{german_date(to)}" if from.year == to.year && from.month == to.month
    return "#{from.day}. #{MONTHS[from.month - 1]} bis #{german_date(to)}" if from.year == to.year

    "#{german_date(from)} bis #{german_date(to)}"
  end

  def self.german_date(date)
    "#{date.day}. #{MONTHS[date.month - 1]} #{date.year}"
  end

  def self.german_number(number)
    ActiveSupport::NumberHelper.number_to_delimited(number, delimiter: ".")
  end

  # The graphics' stylesheet with Fira Sans inlined as data URIs (our own
  # files, so the layout may mark it safe), cached until the file changes.
  STYLESHEET = Rails.root.join("app/assets/stylesheets/press_graphic.css")
  FONT_DIR = Rails.root.join("node_modules/@kern-ux/native/dist/fonts/fira-sans")
  FONTS = {
    400 => "FiraSans-Regular.woff2", 600 => "FiraSans-SemiBold.woff2",
    700 => "FiraSans-Bold.woff2", 800 => "FiraSans-ExtraBold.woff2"
  }.freeze

  def self.stylesheet
    mtime = File.exist?(STYLESHEET) ? File.mtime(STYLESHEET).to_i : 0
    if @stylesheet.nil? || @stylesheet_mtime != mtime
      @stylesheet = font_faces + (File.exist?(STYLESHEET) ? File.read(STYLESHEET) : "")
      @stylesheet_mtime = mtime
    end
    @stylesheet
  end

  # A missing font file is skipped with one warning per stylesheet build: the
  # graphic then falls back to Arial and fits its texts differently.
  def self.font_faces
    FONTS.filter_map do |weight, file|
      path = FONT_DIR.join(file)
      unless File.exist?(path)
        Rails.logger.warn("[Press] Font #{file} missing in #{FONT_DIR}, the graphics fall back to Arial")
        next
      end

      encoded = Base64.strict_encode64(File.binread(path))
      "@font-face{font-family:\"Fira Sans\";font-style:normal;font-weight:#{weight};" \
        "src:url(\"data:font/woff2;base64,#{encoded}\") format(\"woff2\");}\n"
    end.join
  end

  # The wave bands of the platform's graphics (SocialGraphic.tsx), in CSS px:
  # the cap at the top (edge 104–162) and the foot (edge from 846, on the
  # infographic from 948). Each band fills from its edge to the edge of the
  # graphic, the next one covers it. [[fill, path]], fills: light, primary,
  # deep, accent (the swoosh on the primary ground).
  module Waves
    module_function

    # A smooth curve through the points (Catmull-Rom as cubic Béziers).
    def through(points)
      at = ->(index) { points[index.clamp(0, points.size - 1)] }
      points.each_cons(2).with_index.map do |(start, finish), index|
        before = at.call(index - 1)
        after = at.call(index + 2)
        first = [start[0] + ((finish[0] - before[0]) / 6.0), start[1] + ((finish[1] - before[1]) / 6.0)]
        second = [finish[0] - ((after[0] - start[0]) / 6.0), finish[1] - ((after[1] - start[1]) / 6.0)]
        "C #{[*first, *second, *finish].map { |value| value.round(1) }.join(' ')}"
      end.join(" ")
    end

    def down(points, height)
      x, y = points.first
      "M#{x} #{y} #{through(points)} V#{height} H#{x} Z"
    end

    def up(points)
      last = points.last
      "M#{last[0]} 0 V#{last[1]} #{through(points.reverse)} V0 Z"
    end

    def cap(width)
      if width > 1080
        [["light", up([[0, 150], [460, 146], [1000, 132], [1460, 150], [1920, 162]])],
         ["deep", up([[0, 148], [360, 141], [780, 124], [1140, 104]])],
         ["primary", up([[0, 132], [320, 124], [780, 112], [1240, 122], [1600, 136], [1920, 144]])]]
      else
        [["light", up([[0, 150], [260, 146], [560, 132], [820, 150], [1080, 162]])],
         ["deep", up([[0, 148], [200, 141], [440, 124], [640, 104]])],
         ["primary", up([[0, 132], [180, 124], [440, 112], [700, 122], [900, 136], [1080, 144]])]]
      end
    end

    def foot(width, height)
      if width > 1080
        [["light", down([[0, 1000], [480, 1012], [1000, 996], [1480, 966], [1920, 948]], height)],
         ["primary", down([[0, 1014], [480, 1026], [1000, 1010], [1480, 980], [1920, 962]], height)],
         ["deep", down([[0, 1026], [480, 1040], [1000, 1022], [1480, 994], [1920, 976]], height)]]
      else
        [["light", down([[0, 912], [250, 926], [540, 906], [820, 866], [1080, 846]], height)],
         ["primary", down([[0, 930], [250, 944], [540, 926], [820, 886], [1080, 864]], height)],
         ["deep", down([[0, 944], [250, 958], [540, 940], [820, 902], [1080, 882]], height)]]
      end
    end

    # The calm foot on the primary ground (kennzahl): a thin swoosh, then the dark shade.
    def foot_on_primary(height)
      [["accent", down([[0, 920], [280, 936], [580, 914], [860, 872], [1080, 852]], height)],
       ["deep", down([[0, 934], [280, 950], [580, 928], [860, 888], [1080, 868]], height)]]
    end
  end

  private

    def look
      @look ||= Press::Look.new(@projekt)
    end

    def check_variant!(variant)
      raise ArgumentError, "unknown press graphic #{variant.inspect}" unless VARIANTS.key?(variant)
    end

    def layout_of(variant)
      variant == "infografik_grau" ? "infografik" : variant
    end

    def values
      @values ||= @content.saved? ? @content.values.to_h : {}
    end

    def text(key)
      values[key].to_s.strip
    end

    # Saved figures with a value and a label, in their order.
    def complete_figures
      Array(values["kennzahlen"]).filter_map do |figure|
        next unless figure.is_a?(Hash)

        value = figure["value"].to_s.strip
        label = figure["label"].to_s.strip
        { "value" => value, "label" => label } if value.present? && label.present?
      end
    end

    def figures_data(limit)
      figures = complete_figures.first(limit)
      return if figures.empty?

      { "headline" => text("headline").presence || self.class.default_headline,
        "dank" => text("dank"), "kennzahlen" => figures }
    end

    def kennzahl_data
      complete_figures.first
    end

    def teilnahme_data
      count = @content.participants_total.to_i
      return unless count.positive?

      from, to = @content.period
      {
        "count" => self.class.german_number(count),
        "unit" => participation_unit(count),
        "period" => from && to ? self.class.german_period(from.to_date, to.to_date) : nil
      }
    end

    # People for one counting phase, participations for a sum over several
    # (the same person may have joined more than one phase).
    def participation_unit(count)
      unit = @content.participations? ? "participations" : "people"
      I18n.t("#{SCOPE}.graphics.units.#{unit}", count: count, locale: :de)
    end

    def weiter_data
      next_steps = text("naechste_schritte")
      { "text" => next_steps } if next_steps.present?
    end

    def grover_options(variant)
      width, height, scale = VARIANTS.fetch(variant)
      {
        # Grover lower-cases nested keys before camelising them, so the
        # device scale has to be given in snake case to reach Puppeteer.
        viewport: { width: width, height: height, device_scale_factor: scale },
        full_page: false,
        wait_until: "load",
        execute_script: OVERFLOW_CHECK,
        wait_for_selector: READY_SELECTOR,
        wait_for_selector_options: { timeout: READY_TIMEOUT },
        raise_on_js_error: true,
        timeout: READY_TIMEOUT,
        launch_timeout: READY_TIMEOUT,
        convert_timeout: READY_TIMEOUT
      }
    end

    # Runs Grover in a thread of its own and waits at most RENDER_DEADLINE:
    # Grover reads the worker's answer without any timeout, so a wedged Chrome
    # would otherwise hold the Puma thread. On the deadline the Node worker is
    # sent TERM (Puppeteer then closes its Chrome) and Timeout::Error raised.
    def render(grover)
      worker = Thread.new do
        Thread.current.report_on_exception = false
        grover.to_png
      end
      return worker.value if worker.join(RENDER_DEADLINE)

      stop_renderer(grover)
      worker.kill unless worker.join(STOP_GRACE)
      raise Timeout::Error, "renderer took longer than #{RENDER_DEADLINE} s"
    end

    # Grover keeps its Node process in Processor#wait_thr (private, hence the
    # instance variables); anything missing just means there is nothing to stop.
    def stop_renderer(grover)
      wait_thr = grover.instance_variable_get(:@processor)&.instance_variable_get(:@wait_thr)
      Process.kill("TERM", wait_thr.pid) if wait_thr.respond_to?(:alive?) && wait_thr.alive?
    rescue StandardError => e
      Rails.logger.warn("[Press] Renderer not stopped: #{e.class}")
    end

    def overflow_fields(message)
      list = message.to_s[/#{Regexp.escape(OVERFLOW_PREFIX)}([a-z_,]+)/, 1]
      return if list.blank?

      list.split(",").compact_blank.uniq
    end

    # The page's HTML, with every failure of the template or of the look
    # (images, colours) mapped like a renderer failure: never a 500.
    def page_html(variant)
      html(variant)
    rescue StandardError => e
      raise renderer_unavailable(e, variant)
    end

    # A deadline: ours, Puppeteer's, or the page's own (OVERFLOW_CHECK).
    def timeout?(error)
      error.is_a?(Timeout::Error) || error.class.name.to_s.include?("Timeout") ||
        error.message.to_s.include?("press-timeout")
    end

    def renderer_unavailable(error, variant)
      detail = "#{error.class}: #{error.message.to_s.lines.first.to_s.strip}"
      Rails.logger.warn("[Press] Graphic #{variant} of projekt ##{@projekt.id} not rendered: #{detail}")
      if defined?(Sentry)
        Sentry.capture_exception(error, extra: { projekt_id: @projekt.id, stage: "press_graphic", variant: variant })
      end

      RendererUnavailable.new(detail, timeout: timeout?(error))
    end
end
