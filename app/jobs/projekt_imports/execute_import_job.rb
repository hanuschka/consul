class ProjektImports::ExecuteImportJob < ApplicationJob
  queue_as :projekt_imports
  self.max_run_time = Ai::Settings::JOB_MAX_RUN_TIME
  # A failed run may already have built a projekt, and a retry would build
  # another one; the admin retries from the import page instead.
  self.max_attempts = 1

  BANNER_ASPECT_RATIO = "16:9".freeze

  def perform(projekt_import_id)
    projekt_import = ProjektImport.find(projekt_import_id)
    # The previous submit attempt's warnings go, the analysis stage's stay: an
    # image the uploaded document does not let us read is still unreadable on the
    # second try, and the admin was told about it before the projekt existed.
    projekt_import.start_submit!(projekt_import.analysis_warnings + unapplied_chat_warnings(projekt_import))

    if projekt_import.from_consul_projekt?
      copy_consul_projekt(projekt_import)
      return
    end

    if projekt_import.from_template?
      create_from_template(projekt_import)
      return
    end

    projekt_import.advance_submit_stage!("creating_projekt")
    create_result = ProjektImports::CreateProjektFromImportService.call(projekt_import: projekt_import)
    if !create_result.success?
      projekt_import.mark_failed!(create_result.error, stage: "create_projekt", details: create_result.error_details)
      return
    end

    projekt = create_result.data[:projekt]

    # Content blocks are rendered only now, with the created phases in hand, so
    # links to a participation phase carry its real id and slug. The AI call
    # deliberately runs between the two persistence steps rather than inside
    # either transaction.
    projekt_import.advance_submit_stage!("resolving_content_blocks")
    source_images = ProjektImports::AttachSourceImagesService.call(
      projekt_import: projekt_import,
      projekt: projekt
    )

    resolve_result = ProjektImports::ResolveContentBlocksService.call(
      projekt_import: projekt_import,
      projekt: projekt,
      phases: create_result.data[:phases],
      image_urls: source_images.data[:image_urls]
    )

    if !resolve_result.success?
      projekt_import.add_warning!(I18n.t("adm.projekts.imports.warnings.content_blocks_unresolved"))
      projekt_import.mark_failed!(
        resolve_result.error,
        stage: "resolve_content_blocks",
        details: (resolve_result.error_details || {}).merge("created_projekt_id" => projekt.id)
      )
      return
    end

    projekt_import.advance_submit_stage!("creating_content_blocks")
    blocks_created = create_content_blocks(projekt_import, projekt)
    return if !blocks_created

    ProjektImports::ExternalLinksAuditService.call(projekt_import: projekt_import)

    if source_images.data[:hero_attached]
      projekt_import.update!(image_status: "skipped")
    else
      generate_image_if_requested(projekt_import, projekt)
    end

    projekt_import.update!(status: "completed", error_message: nil)
  rescue StandardError => e
    Rails.logger.error("[ProjektImports::ExecuteImportJob] failed: #{e.message}")
    Sentry.capture_exception(e, extra: { projekt_import_id: projekt_import_id, stage: "execute_import_job" }) if defined?(Sentry)
    pi = ProjektImport.find_by(id: projekt_import_id)
    pi&.mark_failed!(e.message, exception: e)
    raise
  end

  private

  # A copied projekt has no content blocks to resolve and no image prompt to
  # run: the bundle brought both with it. So this path ends where the copier
  # does, with the admin's review edits written on top.
  def copy_consul_projekt(projekt_import)
    projekt_import.advance_submit_stage!("copying_projekt")
    result = ProjektImports::CopyConsulProjektService.call(projekt_import: projekt_import)

    if !result.success?
      projekt_import.mark_failed!(result.error, stage: "copy_projekt", details: result.error_details)
      return
    end

    Array(result.data[:unapplied_changes]).each do |change|
      projekt_import.add_warning!(review_change_warning(change))
    end

    Array(result.data[:skipped_blobs]).each do |blob|
      projekt_import.add_warning!(
        I18n.t("adm.projekts.imports.warnings.blob_skipped", name: blob.to_s)
      )
    end

    projekt_import.update!(status: "completed", image_status: "skipped", error_message: nil)
  end

  # A template is complete as well. What nobody filled in stands in the projekt
  # in square brackets, so the admin is told what to look for.
  def create_from_template(projekt_import)
    projekt_import.advance_submit_stage!("creating_projekt")
    result = ProjektTemplates::CreateProjektService.call(projekt_import: projekt_import)

    if !result.success?
      projekt_import.mark_failed!(result.error, stage: "create_projekt", details: result.error_details)
      return
    end

    open_placeholders = result.data[:open_placeholders]

    if open_placeholders.any?
      projekt_import.add_warning!(
        I18n.t(
          "adm.projekts.templates.warnings.open_places",
          count: open_placeholders.size,
          names: open_placeholders.join("; ")
        )
      )
    end

    projekt_import.update!(status: "completed", image_status: "skipped", error_message: nil)
  end

  # Names a review-form change the projekt did not take, so the source's value
  # left in its place is not mistaken for the admin's choice.
  def review_change_warning(change)
    case change[:field]
    when :name
      I18n.t("adm.projekts.imports.warnings.review_change_not_applied.name")
    when :starts_at
      I18n.t("adm.projekts.imports.warnings.review_change_not_applied.starts_at")
    when :ends_at
      I18n.t("adm.projekts.imports.warnings.review_change_not_applied.ends_at")
    when :phase_name
      phase_name_warning(change)
    end
  end

  def phase_name_warning(change)
    if change[:current_name].blank?
      return I18n.t(
        "adm.projekts.imports.warnings.review_change_not_applied.phase_name_without_current",
        requested: change[:requested_name]
      )
    end

    I18n.t(
      "adm.projekts.imports.warnings.review_change_not_applied.phase_name",
      current: change[:current_name],
      requested: change[:requested_name]
    )
  end

  # Edits only reach ai_result through the chat's edit tools. A conversation the
  # user contributed to that produced no tool call either predates those tools or
  # is one where the model answered in prose without applying anything — either
  # way the projekt is about to be created from unedited data, so say so.
  #
  # Messages carrying a custom_command are generated by the Summarize and
  # Regenerate buttons rather than typed by the admin. Counting them would warn
  # about dropped changes after a single click on a button that never asks for
  # one.
  #
  # tool_activity is compared in raw SQL on purpose: Rails routes
  # where.not(jsonb_column: []) through ArrayHandler, which yields 1 = 1 and
  # silently matches every row.
  def unapplied_chat_warnings(projekt_import)
    ai_chat = projekt_import.ai_chat
    return [] if ai_chat.blank?

    has_user_message = ai_chat.ai_chat_messages.where(role: "user", custom_command: nil).exists?
    return [] if !has_user_message

    journal_entries = ai_chat.ai_chat_messages.where(role: "assistant").pluck(:tool_activity).flatten
    warnings = []

    if journal_entries.none? { |entry| ProjektImports::AiEditJournal.applied?(entry) }
      warnings << submit_warning("chat_changes_not_applied")
    end

    if ProjektImports::AiEditJournal.pending_proposals(journal_entries).any?
      warnings << submit_warning("proposals_pending")
    end

    warnings
  end

  def submit_warning(key)
    {
      "message" => I18n.t("adm.projekts.imports.warnings.#{key}"),
      "stage" => ProjektImport::SUBMIT_WARNING_STAGE,
      "at" => Time.current.iso8601
    }
  end

  # CreateFromImportData writes all blocks in one transaction, so a single
  # invalid block leaves the projekt with none. The projekt itself is already
  # committed by now, so the import is failed while the projekt is kept — the
  # admin can fill the blocks in or delete it.
  def create_content_blocks(projekt_import, projekt)
    ProjektContentBlocks::Services::CreateFromImportData.call(
      projekt: projekt,
      blocks: projekt_import.ai_result["content_blocks"],
      locale: projekt_import.import_locale
    )

    true
  rescue StandardError => e
    Rails.logger.error("[ProjektImports::ExecuteImportJob#create_content_blocks] failed: #{e.message}")
    Sentry.capture_exception(e, extra: { projekt_import_id: projekt_import.id, stage: "create_content_blocks" }) if defined?(Sentry)
    projekt_import.add_warning!(I18n.t("adm.projekts.imports.warnings.content_blocks_unresolved"))
    projekt_import.mark_failed!(
      e.message,
      stage: "create_content_blocks",
      details: { "created_projekt_id" => projekt.id }
    )

    false
  end

  def generate_image_if_requested(projekt_import, projekt)
    if !projekt_import.title_image_generated?
      projekt_import.update!(image_status: "skipped")
      return
    end

    image_prompt = projekt_import.ai_result&.dig("image_prompt")

    if image_prompt.blank?
      projekt_import.update!(image_status: "skipped")
      return
    end

    projekt_import.update!(image_status: "running", submit_stage: "generating_image")

    response = DtApi::Client.new.ai.generate_image(prompt: image_prompt, aspect_ratio: BANNER_ASPECT_RATIO)

    if !response.success?
      projekt_import.update!(image_status: "failed", image_error: "DT image generation failed")
      projekt_import.add_warning!("image_generation: DT returned an error")
      return
    end

    base64 = response.parsed_response["image"]
    if base64.blank?
      projekt_import.update!(image_status: "failed", image_error: "DT returned no image")
      projekt_import.add_warning!("image_generation: DT returned no image")
      return
    end

    attach_image(projekt, base64, response.parsed_response)
    projekt_import.update!(image_status: "completed")
  rescue StandardError => e
    Rails.logger.error("[ProjektImports::ExecuteImportJob#generate_image] failed: #{e.message}")
    Sentry.capture_exception(e, level: :warning, extra: { projekt_import_id: projekt_import.id, stage: "image_generation" }) if defined?(Sentry)
    projekt_import.update!(image_status: "failed", image_error: e.message)
    projekt_import.add_warning!("image_generation: #{e.message}")
  end

  # Raising on failure is deliberate: generate_image_if_requested rescues it and
  # records image_status "failed". Returning quietly would report a completed
  # image generation that attached nothing.
  def attach_image(projekt, base64, response_body)
    result = ::Projekts::AttachPageImageService.call(
      projekt: projekt,
      user: projekt.author,
      data: Base64.decode64(base64),
      filename: "projekt_#{projekt.id}_ai_hero.jpg",
      content_type: "image/jpeg",
      ai_generated: true,
      ai_system: ::DtApi::Resources::Ai.reported_provider(response_body),
      ai_system_version: ::DtApi::Resources::Ai.reported_model(response_body)
    )

    return if result.success?

    raise result.error
  end
end
