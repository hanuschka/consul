# The public page of a project as one document to file: header, content blocks, project
# information and every visible phase, each with what the municipality itself entered. It
# shows what a visitor of the page sees at this moment, whoever downloads it: hidden phases
# and hidden content blocks are left out. Contributions and results are not part of it.
class PdfServices::ProjektArchive
  # Chrome is not there, hangs or answers nonsense.
  RENDERER_ERRORS = Press::Graphics::RENDERER_ERRORS

  STYLESHEET = Rails.root.join("app/assets/stylesheets/pdf/projekt_archive.css")
  OLD_LIBRARY_TOKEN = "template_projekt_library".freeze
  OLD_LIBRARY_BLOCKS = (1..20)
  # A phase may hold thousands of imported places; the document lists the first ones and says so.
  MAX_PLACES = 300

  # The partial with the own content of a phase (adm/projekts/projekts/archive/phases/...).
  PHASE_PARTIALS = {
    "ProjektPhase::VotingPhase" => "voting",
    "ProjektPhase::FormularPhase" => "formular",
    "ProjektPhase::QuestionPhase" => "questions",
    "ProjektPhase::LivestreamPhase" => "livestreams",
    "ProjektPhase::MilestonePhase" => "milestones",
    "ProjektPhase::EventPhase" => "events",
    "ProjektPhase::ArgumentPhase" => "arguments",
    "ProjektPhase::ProjektNotificationPhase" => "notifications",
    "ProjektPhase::LegislationPhase" => "legislation",
    "ProjektPhase::BudgetPhase" => "budget",
    "ProjektPhase::PointOfInterestPhase" => "places",
    "ProjektPhase::IframePhase" => "iframe",
    "ProjektPhase::NewsfeedPhase" => "newsfeed",
    "ProjektPhase::MitmachboxPhase" => "mitmachbox"
  }.freeze

  attr_reader :projekt, :page, :page_url, :created_at

  # `page_url` is the full address of the public project page.
  def initialize(projekt, page_url:, base_url:, created_at: Time.current)
    @projekt = projekt
    @page = projekt.page
    @page_url = page_url
    @images = PdfServices::ArchiveImages.new(base_url: base_url)
    @created_at = created_at
  end

  def title
    page&.title.presence || projekt.name
  end

  def filename
    stem = title.to_s.parameterize.first(60).delete_suffix("-").presence || "projekt-#{projekt.id}"
    "archiv-#{stem}-#{created_at.strftime("%Y%m%d-%H%M")}.pdf"
  end

  # Not visible to citizens at this moment; the document says so.
  def unpublished?
    !projekt.activated? || page&.status != "published"
  end

  def header_image
    @header_image ||= @images.image_uri(page&.image)
  end

  def duration
    period(
      (projekt.total_duration_start if projekt.show_start_date_in_frontend?),
      (projekt.total_duration_end if projekt.show_end_date_in_frontend?)
    )
  end

  # The bodies of the description in the order of the page.
  def content_bodies
    @content_bodies ||= raw_content_bodies.reject { |body| blank?(body) }.map { |body| rich(body) }
  end

  def information
    custom_block("projekt_sidebar_#{projekt.id}")
  end

  def tags
    projekt.tags.category.map(&:name)
  end

  def map?
    setting = projekt.projekt_settings.find { |entry| entry.key == "projekt_feature.sidebar.show_map" }
    %w[active t].include?(setting&.value)
  end

  def phases
    @phases ||= projekt.projekt_phases.includes(:translations).active.frontend_visible.to_a
  end

  def phase_partial(phase)
    PHASE_PARTIALS[phase.type]
  end

  def phase_period(phase)
    period(phase.start_date, phase.end_date)
  end

  def phase_intro(phase)
    custom_block("projekt_footer_tab_explainer_#{phase.id}")
  end

  def phase_outro(phase)
    custom_block("projekt_footer_tab_outro_#{phase.id}")
  end

  def phase_information(phase)
    custom_block("projekt_phase_footer_sidebar_#{phase.id}")
  end

  def phase_url(phase)
    "#{page_url}?projekt_phase_id=#{phase.id}#projekt-footer"
  end

  # HTML of an editor, ready to print. Empty markup gives an empty string.
  def rich(html)
    return "".html_safe if blank?(html)

    PdfServices::ArchiveHtml.call(html, images: @images, page_url: page_url)
  end

  def image_uri(image)
    @images.image_uri(image)
  end

  def period(from, to)
    from = from&.to_date
    to = to&.to_date
    return if from.nil? && to.nil?

    key = { [true, true] => :range, [true, false] => :from }.fetch([from.present?, to.present?], :until)
    I18n.t("adm.projekts.projekts.archive.period.#{key}", from: date(from), to: date(to))
  end

  def date(value)
    I18n.l(value.to_date, format: "%d.%m.%Y") if value
  end

  def time(value)
    return if value.nil?

    value = value.in_time_zone
    I18n.t("adm.projekts.projekts.archive.date_and_time", date: date(value), time: value.strftime("%H:%M"))
  end

  # Start and end of an appointment; the date stands once when both are on one day.
  def time_span(from, to)
    return time(from) if to.nil?
    return "#{time(from)} – #{time(to)}" if from.to_date != to.to_date

    I18n.t("adm.projekts.projekts.archive.date_and_times",
           date: date(from), from: from.in_time_zone.strftime("%H:%M"), to: to.in_time_zone.strftime("%H:%M"))
  end

  def stylesheet(html)
    [Press::Graphics.font_faces, File.read(STYLESHEET), PdfServices::ArchiveIcons.stylesheet(html)].join("\n")
  end

  # The colour of the project for lines and headings, dark enough to read on white.
  def palette
    @palette ||= Press::Look.new(projekt).palette
  end

  private

    def raw_content_bodies
      if projekt.new_content_block_mode?
        projekt.content_blocks.order(:position).select(&:publicly_visible?).map(&:body)
      elsif page&.content.to_s.include?(OLD_LIBRARY_TOKEN)
        OLD_LIBRARY_BLOCKS.filter_map { |number| visible_block("projekt_library_#{projekt.id}_#{number}")&.body }
      else
        [page&.content]
      end
    end

    def custom_block(key)
      rich(visible_block(key)&.body)
    end

    # Looked up only: render_custom_block would create a missing block and add the editor.
    def visible_block(key)
      block = SiteCustomization::ContentBlock.find_custom_block(key)
      block if block&.publicly_visible?
    end

    def blank?(html)
      return true if html.blank?

      fragment = Nokogiri::HTML::DocumentFragment.parse(html)
      fragment.text.gsub(/[[:space:]]/, "").empty? &&
        fragment.at_css("img, iframe, oembed, embed, object, hr, [data-map], .js-projekt-map-embed").nil?
    end
end
