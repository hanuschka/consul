class UserResources::FormComponent < ApplicationComponent
  include TranslatableFormHelper
  include GlobalizeHelper

  delegate :suggest_data, :current_user, :projekt_phase_feature?, to: :helpers

  # The AI flow sets a note above the fields and its own buttons in place of the submit
  # button. Its head is the block of the component and stands above both columns.
  renders_one :lead
  renders_one :actions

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

  # The AI flow hands the form a draft that is stored already and still has to pass what
  # a new entry has to pass: the consent, and what the phase asks for.
  def creating?
    resource.new_record? || @embbeded_in_ai_flow || continuing_draft?
  end

  # A draft from the account of its author: stored, and still to be handed in.
  def continuing_draft?
    resource.persisted? && resource.try(:saved_draft?).present?
  end

  # Whoever has a draft can save it again, even when the phase no longer offers new ones.
  def show_draft_button?
    return false if editing? || @embbeded_in_ai_flow
    return false if !resource.is_a?(Proposal) && !resource.is_a?(Budget::Investment)

    continuing_draft? || helpers.saving_drafts_offered?(projekt_phase)
  end

  # The AI flow of the old look shows the form inside its own card: without the side
  # column, and the check before sending is left to the server.
  def compact?
    @embbeded_in_ai_flow && !Setting.new_design_enabled?
  end

  def ai_flow_class
    return "" unless @embbeded_in_ai_flow

    compact? ? " -embbeded-in-ai-flow" : " dt-ai-flow"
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

  # A contribution filed for somebody else carries that name on its card, so
  # the tile does too. The script follows the name field from here on.
  def preview_author_name
    on_behalf_of_name || preview_own_name
  end

  def preview_author_initial
    on_behalf_of_name&.first&.upcase || preview_own_initial
  end

  # What the card says when nobody else is named. A guest is "Guest" there, as on the
  # published card: the username of a guest is the key of its session.
  def preview_own_name
    preview_author.guest? ? User.human_attribute_name(:guest) : preview_author.name
  end

  def preview_own_initial
    preview_author.guest? ? preview_own_name.first.upcase : preview_author.first_letter_of_name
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
    return true unless phased?

    projekt_phase.present?
  end

  # Proposals and budget proposals belong to a phase and take the switches of the
  # form from it; ideas and reports from the settings of their module.
  def phased?
    resource.is_a?(Debate) || resource.is_a?(Proposal) || resource.is_a?(Budget::Investment)
  end

  def projekt_phase
    return nil unless phased?

    @projekt_phase ||= resource.projekt_phase
  end

  # The way back names where it leads, as on the detail page.
  def back_link
    return edit_back_link if editing?
    return drafts_back_link if continuing_draft?

    case resource
    when Debate
      helpers.resources_back_link(fallback_path: debates_path, projekt: projekt_phase.projekt)
    when Proposal
      helpers.resources_back_link(fallback_path: proposals_path, projekt: projekt_phase.projekt)
    when Budget::Investment
      helpers.resources_back_link(fallback_path: projekt_page_path || budgets_path, projekt: projekt_phase.projekt)
    when Idea
      helpers.resources_back_link(fallback_path: ideas_path, list_name: t("ideas.index.title"))
    when DeficiencyReport
      helpers.resources_back_link(fallback_path: deficiency_reports_path,
                                  list_name: helpers.deficiency_reports_feature_name)
    end
  end

  def title_max_length
    resource.class.respond_to?(:title_max_length) ? resource.class.title_max_length : Proposal.title_max_length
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
    "-#{resource.model_name.singular.dasherize}"
  end

  def base_class_name
    show_image_input? || show_cover_video_input? ? "" : " -no-image"
  end

  # The title and the intro of the phase (for reports: of the module) invite to send in
  # an entry. The edit page says what it does instead.
  def form_title
    return t("custom.saved_drafts.form_title") if continuing_draft?
    return @title if editing?

    configured_text(:resource_form_title, "new_form_title").presence || @title
  end

  # The intro of the phase or the custom block of the platform. Without either
  # the head only carries the title: the form says nothing a field does not need.
  def form_intro
    @form_intro ||= projekt_phase&.resource_form_intro&.html_safe.presence ||
      helpers.render_custom_block("user_resource_form_#{resource.model_name.singular}")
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
    configured_text(:resource_form_title_placeholder, "new_form_title_placeholder").presence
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

    projekt_phase_feature?(projekt_phase, "form.sentiments") && projekt_phase.sentiments.any?
  end

  # Ideas and reports carry a category, offered as chips. Reports leave it to the AI
  # where the AI sorts them.
  def category_choice
    return @category_choice if defined?(@category_choice)

    @category_choice =
      case resource
      when Idea
        if Idea::Category.exists?
          { attribute: :idea_category_id, categories: Idea::Category.all, id: "idea_category_selector",
            heading: t("ideas.form.category_label"), hint: t("ideas.form.category_hint"), icon: "heart" }
        end
      when DeficiencyReport
        if !DeficiencyReports::AiCategorizationService.enabled? && DeficiencyReport::Category.exists?
          { attribute: :deficiency_report_category_id, categories: DeficiencyReport::Category.all,
            id: "deficiency_report_category_selector", icon: "th-large",
            heading: t("custom.deficiency_reports.form.category.title"),
            hint: t("custom.deficiency_reports.form.category.description") }
        end
      end
  end

  # A category colours the marker on the map; a report may warn before it is chosen.
  def category_options
    category_choice[:categories].map do |category|
      warning = (dom_id(category, :warning_popup) if category.try(:warning_text).present?)

      { value: category.id, text: category.name, icon: category.icon.presence || "circle",
        data: { feature_color: category.color, feature_icon_name: category.icon,
                feature_icon_unicode: AwesomeIcon.find_by(name: category.icon)&.unicode,
                warning_popup: warning }.compact }
    end
  end

  # A report narrows its category down; only the subcategories of the chosen category show.
  def subcategory_options
    return [] unless resource.is_a?(DeficiencyReport) && category_choice

    DeficiencyReport::Subcategory.all.map do |subcategory|
      { value: subcategory.id, text: subcategory.name,
        data: { category_id: subcategory.deficiency_report_category_id } }
    end
  end

  def warning_categories
    return [] unless resource.is_a?(DeficiencyReport) && category_choice

    @warning_categories ||= DeficiencyReport::Category.where.not(warning_text: [nil, ""]).to_a
  end

  def warning_text(category)
    helpers.auto_link_already_sanitized_html(helpers.wysiwyg(category.warning_text))
  end

  # The warning of the chosen category stands below the categories from the start, e.g.
  # when the form comes back with errors.
  def chosen_category?(category)
    resource.public_send(category_choice[:attribute]).to_s == category.id.to_s
  end

  def category_required?
    resource.is_a?(DeficiencyReport) && category_choice.present?
  end

  def show_documents_input?
    form_feature?("allow_attached_documents", "document_upload")
  end

  def show_external_video_input?
    form_feature?("enable_external_video", "external_video")
  end

  # What a budget proposal adds: a guess of the costs and who carries it out.
  def show_user_cost_estimate?
    resource.is_a?(Budget::Investment) && projekt_phase_feature?(projekt_phase, "form.show_user_cost_estimate")
  end

  def show_implementation_choice?
    resource.is_a?(Budget::Investment) &&
      projekt_phase_feature?(projekt_phase, "form.show_implementation_option_fields")
  end

  def implementation_options
    Budget::Investment.implementation_performers.keys.map do |performer|
      { value: performer, text: t("activerecord.attributes.budget/investment.implementation_performers.#{performer}") }
    end
  end

  def show_on_behalf_of?
    !@embbeded_in_ai_flow && helpers.allowed_to_post_on_behalf_of?(current_user, resource)
  end

  def show_intake_channel_select?
    resource.is_a?(DeficiencyReport) &&
      Setting["deficiency_reports.intake_channel_required_for_on_behalf_of"].present? &&
      DeficiencyReport::IntakeChannel.exists?
  end

  def intake_channel_options
    DeficiencyReport::IntakeChannel.all.map { |channel| [channel.name, channel.id] }
  end

  def intake_channel_error
    @intake_channel_error ||= resource.errors.full_messages_for(:deficiency_report_intake_channel_id)
                                             .to_sentence.presence
  end

  # The card is a line until it holds something: a name, or an address the
  # server turned down.
  def on_behalf_of_open?
    [on_behalf_of_name, resource.on_behalf_of_company_name, resource.on_behalf_of_email].any?(&:present?) ||
      on_behalf_of_email_error.present?
  end

  # A validation names its field, a sentence of the account service stands as it is.
  def on_behalf_of_email_error
    @on_behalf_of_email_error ||= resource.errors.where(:on_behalf_of_email).map do |error|
      error.type.is_a?(Symbol) ? error.full_message : error.message
    end.to_sentence.presence
  end

  def on_behalf_of_email_aria
    return { describedby: "sheet_behalf_email_hint" } unless on_behalf_of_email_error

    { invalid: true, describedby: "sheet_behalf_email_error sheet_behalf_email_hint" }
  end

  def voice_assistant_codename
    return if @embbeded_in_ai_flow

    case resource
    when Debate, Proposal
      "proposal_voice_assistant" if phase_voice_assistant?
    when Budget::Investment
      "budget_proposal_voice_assistant" if phase_voice_assistant?
    when DeficiencyReport
      if helpers.deficiency_reports_feature?("voice_assistant") && Ai::Settings.ai_available?
        "deficiency_report_voice_assistant"
      end
    end
  end

  # Reports have no suggestions while the title is typed.
  def title_suggest_data
    suggest_data(resource) unless resource.is_a?(DeficiencyReport)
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

    form_feature?("allow_attached_image", "image_upload")
  end

  def show_cover_video_input?
    resource.respond_to?(:cover_video) && projekt_phase_feature?(projekt_phase, "form.allow_cover_video")
  end

  def show_map_input?
    return true if resource.is_a?(Idea)

    form_feature?("show_map", "show_map") || resource.map_location.present?
  end

  # A report needs its place unless the platform lets it go without.
  def map_required?
    resource.is_a?(DeficiencyReport) && resource.map_location_required? && show_map_input?
  end

  # The ids of the hidden fields of the map; the map script finds them by these.
  def map_nesting_prefix
    case resource
    when Budget::Investment then "budget_investments"
    when DeficiencyReport then "deficiency_report"
    else "proposals"
    end
  end

  # The districts of the platform move the map of a report to them.
  def districts
    return [] unless resource.is_a?(DeficiencyReport)

    @districts ||= RegisteredAddress::District.joins(:map_location).order(id: :asc)
  end

  def show_sidebar?
    !compact?
  end

  def show_back_button?
    !@embbeded_in_ai_flow
  end

  # The tile shows how the contribution will look in the overview.
  def show_preview?
    show_sidebar? && !resource.is_a?(Debate)
  end

  # The tile the preview imitates: the card of the list the contribution lands in.
  def preview_item_class
    "#{resource.class.name.underscore}-list-item"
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
    fields = [:title]
    fields << :description if description_required?
    return fields unless creating?

    fields << :labels if show_labels_selector? && resource_answers?(:labels_available?)
    fields << :sentiment if show_sentiments_selector? && resource_answers?(:sentiment_required?)
    fields << :category if category_required?
    fields << :map if map_required?
    fields << :terms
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

  # Reports can be sent without a description; every other module asks for one.
  # Read from the validation, like the length of the title.
  def description_required?
    resource.class.translation_class.validators_on(:description).any? { |validator| validator.kind == :presence }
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
      path = resource.is_a?(Budget::Investment) ? budget_investment_path(resource.budget, resource) : polymorphic_path(resource)

      link_to(path, class: "back dt-back-link") do
        tag.span(class: "icon-angle-left") + t("custom.user_resources.sheet.edit.back")
      end
    end

    def drafts_back_link
      link_to(account_path(anchor: Users::Account::DraftsComponent::ANCHOR), class: "back dt-back-link") do
        tag.span(class: "icon-angle-left") + t("custom.saved_drafts.back")
      end
    end

    # A budget proposal is sent in from the page of its project.
    def projekt_page_path
      page = projekt_phase.projekt&.page

      page_path(page.slug, projekt_phase_id: projekt_phase.id) if page.present?
    end

    # A part of the form a module switches on: the phase for proposals and budget
    # proposals, the settings of the module for ideas and reports.
    def form_feature?(phase_feature, module_setting)
      case resource
      when Idea then helpers.ideas_feature?(module_setting)
      when DeficiencyReport then helpers.deficiency_reports_feature?(module_setting)
      else projekt_phase_feature?(projekt_phase, "form.#{phase_feature}")
      end
    end

    # A text of the form the phase defines, for reports the settings of the module.
    def configured_text(phase_attribute, report_setting)
      if resource.is_a?(DeficiencyReport)
        helpers.setting_text("deficiency_reports.#{report_setting}")
      else
        projekt_phase&.public_send(phase_attribute)
      end
    end

    def phase_voice_assistant?
      projekt_phase_feature?(projekt_phase, "form.voice_assistant") && Ai::Settings.voice_assistant_allowed?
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

    def on_behalf_of_name
      resource.try(:on_behalf_of).presence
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
