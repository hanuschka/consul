require "stringio"

# The two downloads of the tab „Presse & Veröffentlichung“ that bundle several
# files into a ZIP:
#
#   social  the available square PNGs of Press::Graphics::SOCIAL
#   press   pressemitteilung.docx and amtsblatt.docx (only the drafted texts),
#           infografik.png, infografik-graustufen.png, pressefoto.png (only
#           with a selected Mitmachbox phase that has a platform project) and
#           bildunterschrift.txt
#
# Everything is rendered one after the other in the request. A part that
# cannot be made (Chrome down, a text that does not fit, the platform not
# answering) is left out and named in Result#missing; the ZIP then carries a
# fehlt.txt with the same names. A graphic that is simply not available (no
# saved figure yet) is not offered and not missing. After a renderer timeout
# no further graphic is rendered (Chrome evidently hangs), so the request
# waits for roughly one deadline; the remaining ones are named missing.
#
# Result#data is the ZIP's bytes, nil when there is nothing to put in (the
# caption alone is no package).
class Press::Package
  Result = Struct.new(:data, :filename, :missing)

  SCOPE = "adm.projekts.projekts.press".freeze
  PRESS_PHOTO_VARIANT = "pressefoto".freeze
  DOCX_ENTRIES = { "press_release" => "pressemitteilung.docx", "amtsblatt" => "amtsblatt.docx" }.freeze
  # After this many seconds of local rendering the platform photo is skipped
  # (and named missing): a hung platform would otherwise push the request past
  # a reverse proxy's timeout and the admin would get no ZIP at all.
  PHOTO_BUDGET = 35
  PRESS_PNG_NAMES = { "infografik" => "infografik.png", "infografik_grau" => "infografik-graustufen.png" }.freeze

  # One file of the ZIP: PNG and DOCX are stored (they are compressed
  # already), text is deflated.
  Entry = Struct.new(:name, :data, :stored)

  def initialize(projekt, content:, graphics: nil, acting_user: nil)
    @projekt = projekt
    @content = content
    @graphics = graphics || Press::Graphics.new(projekt, content: content)
    @acting_user = acting_user
  end

  def social
    @entries = []
    @missing = []
    @overflows = {}
    render_variants(Press::Graphics::SOCIAL)

    result("social-media")
  end

  def press
    @entries = []
    @missing = []
    @overflows = {}
    @started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    add_texts
    render_variants(Press::Graphics::PRESS)
    add_press_photo
    add_caption if @entries.any?

    result("pressepaket")
  end

  private

    def result(stem)
      filename = "#{stem}-#{@graphics.slug}-#{Date.current.iso8601}.zip"
      return Result.new(nil, filename, @missing) if @entries.empty?

      add_missing_list
      Result.new(zip, filename, @missing)
    end

    def zip
      buffer = Zip::OutputStream.write_buffer(StringIO.new) do |stream|
        @entries.each do |entry|
          if entry.stored
            stream.put_next_entry(entry.name, "", Zip::ExtraField.new, Zip::Entry::STORED)
          else
            stream.put_next_entry(entry.name)
          end
          stream.write(entry.data)
        end
      end

      buffer.string
    end

    def add(name, data, stored: true)
      @entries << Entry.new(name, data, stored)
    end

    def render_variants(variants)
      chrome_hangs = false

      @graphics.entries(variants).each do |entry|
        next unless entry["available"]

        variant = entry["variant"]
        if chrome_hangs
          @missing << variant_label(variant)
          next
        end

        begin
          add(entry_name(variant), @graphics.png(variant))
        rescue Press::Graphics::RendererUnavailable => e
          chrome_hangs = e.timeout?
          @missing << variant_label(variant)
        rescue Press::Graphics::Overflow => e
          @missing << variant_label(variant)
          @overflows[variant_label(variant)] = e.fields
        rescue Press::Graphics::Unavailable
          @missing << variant_label(variant)
        end
      end
    end

    # Social: the graphic's own filename; press: the fixed names of the package.
    def entry_name(variant)
      PRESS_PNG_NAMES.fetch(variant) { @graphics.filename(variant) }
    end

    def variant_label(variant)
      group = Press::Graphics::PRESS.include?(variant) ? "press" : "graphics"
      I18n.t("#{SCOPE}.#{group}.variants.#{variant}", locale: :de)
    end

    def add_texts
      DOCX_ENTRIES.each do |kind, name|
        text = @content.text(kind)
        next if text.blank?

        add(name, Press::Docx.call(kind: kind, projekt: @projekt, text: text))
      end
    end

    def add_caption
      caption = [@graphics.caption, @graphics.credit].compact.join("\n\n")

      add("bildunterschrift.txt", "#{caption}\n", stored: false)
    end

    def add_missing_list
      return if @missing.empty?

      lines = [I18n.t("#{SCOPE}.press.missing", names: @missing.join(", "), locale: :de)]
      @overflows.each do |label, fields|
        reason = I18n.t("#{SCOPE}.graphics.reasons.overflow", fields: Press::Graphics.field_labels(fields, locale: :de),
                                                              locale: :de)
        lines << "#{label}: #{reason}"
      end
      add("fehlt.txt", "#{lines.join("\n")}\n", stored: false)
    end

    # The platform's press photo of the first selected Mitmachbox phase whose
    # survey has a platform project and that delivers it. Nothing to ask (no
    # such phase, platform not configured, no project) leaves it out silently;
    # when the platform was asked and did not deliver, it is named missing.
    def add_press_photo
      return unless Mitmachbox.configured?

      phases = Array(@content.selected_phases).select do |phase|
        phase.is_a?(ProjektPhase::MitmachboxPhase) && phase.remote_survey_created?
      end
      return if phases.empty?
      if over_budget?
        @missing << I18n.t("#{SCOPE}.press.photo", locale: :de)
        return
      end

      photo, asked = fetch_press_photo(Mitmachbox::Client.new(acting_user: @acting_user), phases)
      if photo
        add("pressefoto.png", photo)
      elsif asked
        @missing << I18n.t("#{SCOPE}.press.photo", locale: :de)
      end
    end

    def over_budget?
      @started && Process.clock_gettime(Process::CLOCK_MONOTONIC) - @started >= PHOTO_BUDGET
    end

    # [bytes or nil, whether the platform was asked at all]. Only the first
    # platform project is asked (each attempt may wait out the client's
    # timeouts); a phase whose survey lookup is refused moves on to the next.
    def fetch_press_photo(client, phases)
      asked = false

      phases.each do |phase|
        project_id = begin
          platform_project_id(client, phase)
        rescue Mitmachbox::Error, JSON::ParserError => e
          # JSON::ParserError: a 200 whose body is no JSON, treated as a refusal
          Rails.logger.warn("[Press] Survey of phase ##{phase.id} not read for the press photo: #{e.class}")
          asked = true
          # Unreachable: no further phase is asked either.
          return [nil, true] if e.is_a?(Mitmachbox::ConnectionError)

          next
        end
        next if project_id.blank?

        return [press_photo(client, project_id), true]
      end

      [nil, asked]
    end

    def press_photo(client, project_id)
      photo = client.project_results.social_graphic_png(project_id, PRESS_PHOTO_VARIANT, backdrop: nil)

      photo if photo.is_a?(String) && photo.present?
    rescue Mitmachbox::Error, JSON::ParserError => e
      Rails.logger.warn("[Press] Press photo of platform project #{project_id} not fetched: #{e.class}")
      nil
    end

    def platform_project_id(client, phase)
      survey = client.surveys.find(phase.mitmachbox_survey_id)
      project = survey.is_a?(Hash) ? survey["project"] : nil

      project.is_a?(Hash) ? project["id"] : nil
    end
end
