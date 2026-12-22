# Maps a Mitmachbox::Error to its German/English admin text. Kept apart from
# MitmachboxErrorHandling so controllers that only need the text (attribute
# editor, duration save) do not pick up its rescue_from.
module Adm::Projekts::MitmachboxErrorMessages
  API_ERROR_MESSAGE_KEYS = {
    "branch_order_violation" => "branch_order",
    "condition_order_violation" => "condition_order",
    "condition_dependency" => "condition_dependency",
    "random_position_logic" => "random_position_conflict",
    "random_position_partial_skip" => "random_position_conflict",
    "survey_not_started" => "survey_not_started",
    "translations_incomplete" => "translations_incomplete",
    "easy_language_unreviewed" => "easy_language_unreviewed",
    "version_immutable" => "version_immutable",
    "translation_running" => "translation_running",
    "unknown_language" => "unknown_language",
    "project_archived" => "project_archived",
    "invalid_project" => "invalid_project",
    "foreign_project" => "foreign_project",
    "building_block_exists" => "building_block_exists",
    "duplicate_protection_locked" => "duplicate_protection_locked",
    "invalid_duplicate_protection" => "invalid_duplicate_protection",
    "codes_off" => "codes_off",
    "batch_used" => "batch_used",
    "invalid_count" => "invalid_count",
    "too_many" => "too_many",
    "field_not_allowed" => "field_not_allowed",
    "tafel_format" => "tafel_format",
    "upload_busy" => "upload_busy",
    "dauertafel_missing" => "dauertafel_missing",
    "print_orders_disabled" => "print_orders_disabled",
    "email_required" => "email_required",
    "image_unavailable" => "file_unavailable",
    "pdf_unavailable" => "file_unavailable",
    "schedule_unsupported" => "schedule_unsupported",
    "wifi_unsupported" => "wifi_unsupported",
    "assignment_inactive" => "assignment_inactive",
    "round_exists" => "adm.projekts.phases.mitmachbox_rounds.errors.round_exists",
    "round_not_discardable" => "adm.projekts.phases.mitmachbox_rounds.errors.round_not_discardable",
    "consul_survey" => "adm.projekts.phases.mitmachbox_rounds.errors.consul_survey",
    "comparison_locked" => "adm.projekts.phases.mitmachbox_questions.comparison_locked.note",
    "comparison_changed" => "adm.projekts.phases.mitmachbox_questions.comparison_locked.changed",
    "insights_not_approved" => "insights_not_approved",
    "invalid_result_tafel" => "result_tafel_invalid",
    "result_tafel_incomplete" => "result_tafel_invalid",
    "result_tafel_mentions_location" => "mentions_location",
    "social_graphic_mentions_location" => "mentions_location",
    "tafel_text_overflow" => "tafel_text_overflow",
    "not_a_foil_project" => "not_a_foil_project",
    "social_graphic_unavailable" => "graphic_unavailable",
    "graphic_unavailable" => "graphic_unavailable",
    "return_label_too_early" => "return_label_too_early",
    "loan_ended" => "loan_ended",
    "loan_unbounded" => "loan_unbounded",
    "dhl_rejected" => "dhl_rejected",
    "dhl_unavailable" => "dhl_unavailable",
    "no_return_label" => "no_return_label",
    "shipper_invalid" => "shipper_invalid",
    "dauertafel_invalid" => "dauertafel_invalid",
    "invalid_source" => "invalid_source",
    "no_upload" => "no_upload",
    "template_without_plate" => "template_without_plate",
    "too_many_files" => "too_many_files",
    "invalid_brand_colors" => "invalid_brand_colors"
  }.freeze

  # Texts that quote a list from the platform's error details: key => the
  # placeholder, the details key it is read from, the separator and the key of
  # the text used when the details carry nothing.
  DETAIL_TEXTS = {
    "result_tafel_invalid" => { placeholder: :errors, detail: "errors", quote: false, separator: "; ", plain: "result_tafel_invalid_plain" },
    "mentions_location" => { placeholder: :passages, detail: "passages", quote: true, separator: ", ", plain: "mentions_location_plain" },
    "dauertafel_invalid" => { placeholder: :errors, detail: "errors", quote: false, separator: "; ", plain: "dauertafel_invalid_plain" }
  }.freeze

  private

    # A value is either a key below adm.projekts.mitmachbox.errors or a full
    # key (starts with "adm."). Texts with a placeholder (round_exists: n,
    # comparison_changed: questions) get it from the caller via interpolations;
    # without it (or with only some of them) the status-based text is shown
    # instead of raising.
    def mitmachbox_error_message(error, **interpolations)
      message_key = API_ERROR_MESSAGE_KEYS[error.api_code]
      message_key = "single_open_answer" if message_key.nil? && second_open_answer?(error)
      if message_key
        message_key, interpolations = detail_text(message_key, error, interpolations)
        key = message_key.start_with?("adm.") ? message_key : "adm.projekts.mitmachbox.errors.#{message_key}"
        begin
          return interpolated_mitmachbox_text(key, interpolations)
        rescue I18n::MissingInterpolationArgument
          # fall through to the status-based text below
        end
      end

      case error
      when Mitmachbox::ConnectionError
        t("adm.projekts.mitmachbox.errors.connection")
      when Mitmachbox::AuthError
        t("adm.projekts.mitmachbox.errors.auth")
      when Mitmachbox::ForbiddenError
        t("adm.projekts.mitmachbox.errors.forbidden")
      when Mitmachbox::NotFoundError
        t("adm.projekts.mitmachbox.errors.not_found")
      when Mitmachbox::ConflictError
        text_with_platform_message("conflict", error.api_message)
      when Mitmachbox::ValidationError
        text_with_platform_message("validation", error.api_message)
      else
        t("adm.projekts.mitmachbox.errors.generic")
      end
    end

    # For the texts of DETAIL_TEXTS: fills the placeholder from error.details
    # unless the caller gave it, or switches to the text without the list when
    # the details have none. Other keys pass through unchanged.
    def detail_text(message_key, error, interpolations)
      spec = DETAIL_TEXTS[message_key]
      return [message_key, interpolations] if spec.nil? || interpolations.key?(spec[:placeholder])

      listed = mitmachbox_detail_list(error, spec[:detail], quote: spec[:quote]).join(spec[:separator])
      return [spec[:plain], interpolations] if listed.blank?

      [message_key, interpolations.merge(spec[:placeholder] => listed)]
    end

    # The entries of a list in the platform's error details as plain strings:
    # a hash entry gives its message (or its string form), blanks are dropped.
    # They are plain text; the views escape them like any other message.
    def mitmachbox_detail_list(error, detail_key, quote:)
      details = error.details
      entries = details.is_a?(Hash) ? Array.wrap(details[detail_key]) : []

      entries.filter_map do |entry|
        text = entry.is_a?(Hash) ? (entry["message"] || entry[:message] || entry).to_s : entry.to_s
        text = text.strip
        next if text.empty?

        quote ? "„#{text}“" : text
      end
    end

    # I18n skips interpolation when no values are given, which would leave a
    # raw %{n} in the text; interpolating the empty set raises for it instead.
    # Values are never re-interpolated, so a "%{" inside one is shown as is.
    def interpolated_mitmachbox_text(key, interpolations)
      return t(key, **interpolations) if interpolations.any?

      I18n.interpolate(t(key), {})
    end

    # The platform has no code of its own for a second free-text option: it
    # answers with a plain record validation on the open_answer attribute.
    # Its only other refusal there is the rating question, and Consul never
    # sends open_answer for one (MitmachboxOptionsController), so any message
    # on that attribute means the second option, whatever its wording.
    def second_open_answer?(error)
      return false unless error.is_a?(Mitmachbox::ValidationError)

      messages = error.details.is_a?(Hash) ? Array(error.details["open_answer"]) : []
      messages.any?(&:present?)
    end

    # Words that tell a German platform message from an English one. The
    # platform writes most of its own messages in German, but Rails' record
    # validations and some older ones come in English.
    GERMAN_WORDS = /[äöüß]|\b(der|die|das|den|dem|des|nicht|bitte|ist|sind|ein|eine|einen|es|gibt|noch|kann|
                    wurde|und|mit|für|zuerst|kein|keine|sie|schon|zu)\b/xi
    ENGLISH_WORDS = /\b(the|is|are|was|a|of|this|that|cannot|can't|must|already|only|first|be|has|not|no|to|
                     on|and|with|for|yet|exists)\b/xi

    # The status-based text with the platform's own message, when that message
    # is in the admin's language; otherwise the same text without it, rather
    # than an English sentence inside a German one (or the other way round).
    def text_with_platform_message(key, message)
      return t("adm.projekts.mitmachbox.errors.#{key}", message: message) if message_in_locale?(message.to_s)

      t("adm.projekts.mitmachbox.errors.#{key}_plain")
    end

    # A message without telling words counts as German, the platform's
    # language; it is left out only when English words outnumber German ones.
    def message_in_locale?(message)
      return false if message.strip.empty?

      english = message.scan(ENGLISH_WORDS).size > message.scan(GERMAN_WORDS).size
      I18n.locale.to_s.start_with?("en") ? english : !english
    end
end
