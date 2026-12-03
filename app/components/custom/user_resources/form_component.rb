class UserResources::FormComponent < ApplicationComponent
  include TranslatableFormHelper
  include GlobalizeHelper

  delegate :suggest_data, :current_user, :projekt_phase_feature?, to: :helpers

  attr_reader :resource

  # The day the preview tile names below the author: the day the entry came in, today
  # for one that is still being written.
  def preview_date
    (resource.try(:published_at) || resource.created_at || Time.current).to_date
  end

  # editing: the page changes a stored entry. Said by the view and not read from the
  # entry, because a draft that waits for its check is stored and still being sent in.
  def initialize(resource, url:, title:, embbeded_in_ai_flow: false, editing: false)
    @resource = resource
    @title = title
    @url = url
    @embbeded_in_ai_flow = embbeded_in_ai_flow
    @editing = editing
  end

  def editing?
    @editing
  end

  # The sentences that speak of sending in have a twin that speaks of saving.
  def sheet_wording(key)
    scope = "custom.user_resources.sheet"

    editing? ? t("#{scope}.edit.#{key}") : t("#{scope}.#{key}")
  end

  def submit_label
    editing? ? t("custom.user_resources.sheet.edit.submit_button") : t("custom.user_resources.form.submit_button")
  end

  # The editor names its tools in the language of the page ("pt-BR" is "pt" to it).
  def editor_language
    I18n.locale.to_s.split("-").first
  end

  # The tile names who wrote the entry. On the edit page that need not be the one who
  # edits: an official account shares its entries with its level.
  def preview_author
    (resource.author if editing? && resource.respond_to?(:author)) || current_user
  end

  # The AI flow's step-2 loader hangs off the form it wraps, so the hook only
  # exists on the embedded render.
  def form_css_class
    classes = ["js-rich-text-form", "user-resource-form"]
    classes << "js-ai-flow-step2-form" if @embbeded_in_ai_flow

    classes.join(" ")
  end

  def similar_contributions_check_running?
    resource.persisted? && resource.similar_contributions_check_processing?
  end

  def render?
    return true unless resource.is_a?(Debate) || resource.is_a?(Proposal)

    projekt_phase.present?
  end

  def projekt_phase
    return nil unless resource.is_a?(Debate) || resource.is_a?(Proposal)

    @projekt_phase ||= resource.projekt_phase
  end

  def back_link
    return edit_back_link if editing?

    case @resource
    when Debate
      debates_back_link_path
    when Proposal
      proposals_back_link_path
    end
  end

  def i18n_scope
    case @resource
    when Debate
      "debates"
    when Proposal
      "proposals"
    when Idea
      "ideas"
    end
  end

  def debates_back_link_path
    helpers.resources_back_link(fallback_path: debates_path, projekt_text: back_to_projekt_text)
  end

  def proposals_back_link_path
    helpers.resources_back_link(fallback_path: proposals_path, projekt_text: back_to_projekt_text)
  end

  def title_max_length
    case resource
    when Debate
      Debate.title_max_length
    else
      Proposal.title_max_length
    end
  end

  # Citizens write with the short toolbar of the sheet. Whoever the setting
  # "extended editor for admins" grants the full editor keeps every tool.
  def short_editor?
    helpers.ck_editor_class(current_user) != "extended-a"
  end

  # The limit the model checks on save: a phase can set its own for proposals.
  # Nil for a class that does not limit its description (ideas): no counter.
  def description_max_length
    if resource.is_a?(Proposal)
      (projekt_phase&.option("form.description_max_length").presence || Proposal.description_max_length).to_i
    elsif resource.class.respond_to?(:description_max_length)
      resource.class.description_max_length
    end
  end

  # Counted the way Measurable counts on save: text only, without tags, spaces
  # and line breaks.
  def description_length(description)
    helpers.strip_tags(description.to_s)
      .delete("\n\r ")
      .gsub(/[\u202F\u00A0\u2000\u2001\u2003]/, "")
      .length
  end

  def banner_class_name
    "-#{resource.class.name.downcase}"
  end

  def base_class_name
    class_name = ""

    unless helpers.projekt_phase_feature?(projekt_phase, "form.allow_attached_image") || resource.is_a?(Idea)
      class_name += " -no-image"
    end

    class_name
  end

  # The title and the intro of the phase invite to send in an entry. The edit page
  # says what it does instead.
  def form_title
    return @title if editing?

    projekt_phase&.resource_form_title&.presence || @title
  end

  # The intro of the phase or the custom block of the platform. Without either
  # the head only carries the title: the form says nothing a field does not need.
  def form_intro
    @form_intro ||= projekt_phase&.resource_form_intro&.html_safe.presence ||
      helpers.render_custom_block("user_resource_form_#{resource.class.name.downcase}")
  end

  # An empty block that an admin can edit in place still has to be rendered,
  # and so does an intro that only holds a picture or a frame.
  def form_intro?
    return false if editing?

    helpers.strip_tags(form_intro).present? ||
      form_intro.match?(/<(img|iframe|video|figure)\b/i) ||
      form_intro.include?("js-site-content-block")
  end

  # Only a placeholder the phase defines itself is shown: the label above the
  # field already says what belongs in it.
  def title_placeholder
    projekt_phase&.resource_form_title_placeholder&.presence
  end

  def description_placeholder
    projekt_phase&.resource_form_description_placeholder&.presence
  end

  def show_labels_selector?
    return false unless projekt_phase.present?

    projekt_phase.labels_selector_available?
  end

  # A file the server turned down; the form script fills in its name.
  def documents_upload_failed_text
    t("custom.user_resources.sheet.documents_upload_failed", name: "%{name}", limits: documents_limits)
  end

  def show_sentiments_selector?
    return false unless projekt_phase.present?

    projekt_phase_feature?(projekt_phase, "form.sentiments")
  end

  def show_idea_category_selector?
    resource.is_a?(Idea) && Idea::Category.exists?
  end

  def show_documents_input?
    return ideas_feature?("document_upload") if resource.is_a?(Idea)

    projekt_phase_feature?(projekt_phase, "form.allow_attached_documents")
  end

  def show_external_video_input?
    return ideas_feature?("external_video") if resource.is_a?(Idea)

    projekt_phase_feature?(projekt_phase, "form.enable_external_video")
  end

  # A stored link stands in the field as a chip. One the server turned down
  # comes back the way it was typed, next to what is wrong with it.
  def video_added?
    resource.video_url.present? && field_errors[:video].blank?
  end

  def video_provider_name
    t("custom.user_resources.sheet.video_#{video_provider}")
  end

  def video_short_link
    resource.video_url.to_s.strip.sub(%r{\Ahttps?://}i, "").sub(/\Awww\./i, "").chomp("/")
  end

  # Where "Video ansehen" leads. Only a web address becomes a link: the check
  # of the model also lets other kinds of addresses through.
  def video_watch_url
    return unless video_added?

    link = resource.video_url.to_s.strip
    link = "https://#{link}" unless link.match?(/\A[a-z][a-z0-9+.-]*:/i)

    link if link.match?(%r{\Ahttps?://}i)
  end

  def show_image_input?
    return true if resource.is_a?(Idea)

    projekt_phase_feature?(projekt_phase, "form.allow_attached_image")
  end

  def show_map_input?
    return true if resource.is_a?(Idea)

    projekt_phase_feature?(projekt_phase, "form.show_map") || @resource&.map_location.present?
  end

  def map_location
    resource.map_location ||
      resource.build_map_location(
        latitude: resource&.projekt_phase&.map_location&.latitude,
        longitude: resource&.projekt_phase&.map_location&.longitude,
        zoom: resource&.projekt_phase&.map_location&.zoom
      )
  end

  def show_sidebar?
    !@embbeded_in_ai_flow
  end

  def show_back_button?
    !@embbeded_in_ai_flow
  end

  # The tile shows how the contribution will look in the overview, which only
  # proposals have in this shape.
  def show_preview?
    show_sidebar? && (resource.is_a?(Proposal) || resource.is_a?(Idea))
  end

  # The tile the preview imitates: the card of the list the contribution lands in.
  def preview_item_class
    "#{resource.class.name.underscore}-list-item"
  end

  # The preview draws the place of a proposal. The cards of ideas show their
  # place as well; their form follows with its own round.
  def preview_shows_place?
    resource.is_a?(Proposal)
  end

  def show_checklist?
    show_sidebar?
  end

  # What has to be filled in before the form can be sent. Labels, sentiment and
  # consent are only validated when the contribution is created.
  def checklist_items
    @checklist_items ||= required_fields.map do |key|
      { key: key, label: checklist_label(key), target: "sheet_field_#{key}" }
    end
  end

  def required_fields
    fields = [:title, :description]
    return fields unless resource.new_record?

    fields << :labels if show_labels_selector? && resource_answers?(:labels_available?)
    fields << :sentiment if show_sentiments_selector? && resource_answers?(:sentiment_required?)
    fields << :terms unless @embbeded_in_ai_flow
    fields
  end

  def checklist_count_text(done)
    t("custom.user_resources.sheet.checklist.count", done: done, total: checklist_items.size)
  end

  def checklist_progress_text(done)
    t("custom.user_resources.sheet.checklist.progress_label", done: done, total: checklist_items.size)
  end

  def field_errors
    @field_errors ||= UserResourceFormErrors.new(resource).to_h
  end

  def error_line(field)
    return if field_errors[field].blank?

    tag.p(class: ["dt-error-text", ("dt-error-general" if field == :general)],
          id: error_id(field),
          role: ("alert" if field == :general)) do
      tag.i(class: "fas fa-exclamation-circle", aria: { hidden: true }) + tag.span(field_errors[field])
    end
  end

  def field_aria(field, required: false, describedby: nil)
    aria = {}
    aria[:required] = true if required
    aria[:invalid] = true if field_errors[field]
    aria[:describedby] = [describedby, (error_id(field) if field_errors[field])].compact.join(" ").presence
    aria.compact
  end

  def image_chosen?
    resource.image&.attachment&.attached? || false
  end

  def chosen_image_url
    return unless image_chosen?

    resource.image.variant((:large if resource.image.persisted?))
  end

  def chosen_image_name
    resource.image&.attachment_file_name if image_chosen?
  end

  def max_documents_allowed
    resource.class.max_documents_allowed
  end

  def max_documents_reached?
    resource.documents.size >= max_documents_allowed
  end

  def documents_limits
    t("custom.user_resources.sheet.documents_limits",
      count: max_documents_allowed,
      formats: Setting.accepted_content_types_for("documents").map(&:upcase).to_sentence,
      size: resource.class.max_file_size)
  end

  def terms_label
    AdminWYSIWYGSanitizer.new.sanitize(
      t("custom.terms.resource_terms.label",
        privacy_link: link_to(t("custom.terms.privacy_link.text"), "/privacy",
                              title: t("shared.target_blank"), target: "_blank"),
        terms_link: link_to(t("custom.terms.terms_link.text"), "/conditions",
                            title: t("shared.target_blank"), target: "_blank"))
    )
  end

  # Everything the behaviour script says to the citizen, so that no sentence
  # lives in JavaScript.
  def sheet_texts
    scope = "custom.user_resources.sheet"
    counts = { done: "%{done}", total: "%{total}" }

    {
      required: required_fields,
      items: checklist_items.to_h { |item| [item[:key], item[:label]] },
      title_min_length: title_min_length,
      count: t("#{scope}.checklist.count", **counts),
      progress_label: t("#{scope}.checklist.progress_label", **counts),
      done_state: t("#{scope}.checklist.done_state"),
      open_state: t("#{scope}.checklist.open_state"),
      error_state: t("#{scope}.checklist.error_state"),
      note_open: sheet_wording("checklist.note_open"),
      note_complete: sheet_wording("checklist.note_complete"),
      note_errors_one: t("#{scope}.checklist.note_errors.one"),
      note_errors_other: t("#{scope}.checklist.note_errors.other", count: "%{count}"),
      short_open: t("#{scope}.checklist.short_open"),
      short_errors: t("#{scope}.checklist.short_errors"),
      drop_here: t("#{scope}.drop_here"),
      video: video_texts,
      errors: UserResourceFormErrors.client_messages(title_min_length: title_min_length)
    }
  end

  # Read from the validation itself, so the check in the browser cannot drift
  # away from the one on the server.
  def title_min_length
    resource.class.translation_class.validators_on(:title)
      .filter_map { |validator| validator.options[:minimum] if validator.kind == :length }
      .first || 0
  end

  private

    # The edit page leads back to the entry it changes, not to a list.
    def edit_back_link
      link_to(polymorphic_path(resource), class: "back dt-back-link") do
        tag.span(class: "icon-angle-left") + t("custom.user_resources.sheet.edit.back")
      end
    end

    def back_to_projekt_text
      return if projekt_phase.blank?

      t("custom.user_resources.sheet.back_to_projekt", name: projekt_phase.projekt.title)
    end

    def checklist_label(key)
      case key
      when :labels
        projekt_phase.labels_name.presence || t("custom.user_resources.sheet.labels_default_name")
      when :sentiment
        projekt_phase.sentiments_name.presence || t("custom.user_resources.sheet.sentiments_default_name")
      else
        t("custom.user_resources.sheet.checklist.items.#{key}")
      end
    end

    def error_id(field)
      "sheet_error_#{field}"
    end

    # The same order as on the detail page: a link that names Vimeo is Vimeo.
    def video_provider
      resource.video_url.to_s.match?(EmbedVideosHelper::VIMEO_REGEX) ? :vimeo : :youtube
    end

    # The browser checks a link by the patterns of the model itself, so the two
    # checks cannot drift apart.
    def video_texts
      scope = "custom.user_resources.sheet"

      {
        patterns: {
          vimeo: EmbedVideosHelper::VIMEO_REGEX.source,
          youtube: EmbedVideosHelper::YOUTUBE_REGEX.source
        },
        names: { vimeo: t("#{scope}.video_vimeo"), youtube: t("#{scope}.video_youtube") },
        added: t("#{scope}.video_added", name: "%{name}"),
        removed: t("#{scope}.video_removed")
      }
    end

    # Not every contribution type knows labels or sentiments.
    def resource_answers?(question)
      resource.respond_to?(question) && resource.public_send(question)
    end
end
