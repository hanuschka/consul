class MitmachboxResponsesController < ApplicationController
  include GuestUsers

  skip_authorization_check only: :create

  # Refusals of the code by the platform: unknown or spent, and spent by a
  # concurrent request in the same moment. Both read the same to the citizen.
  ACCESS_CODE_REFUSALS = %w[access_code_invalid access_code_used].freeze
  # What a refused submission keeps of the free texts in the session cookie,
  # measured as serialized JSON (escaping of & < > " inflates a text up to
  # sixfold), so the cookie never overflows; choices are always kept.
  DRAFT_TEXT_BYTES = 1500
  # Refusals with their own message; every other error reads submit_failed.
  SUBMIT_REFUSALS = {
    "access_code_required" => "access_code_required",
    "version_superseded" => "survey_changed"
  }.freeze

  def create
    @projekt_phase = ProjektPhase.find(params[:id])
    unless @projekt_phase.is_a?(ProjektPhase::MitmachboxPhase)
      return redirect_back(fallback_location: root_path)
    end

    unless @projekt_phase.online_answering_open_for?(current_user)
      return redirect_to(footer_path, alert: mitmachbox_t("closed"))
    end

    establish_guest_session! if current_user.blank?

    survey = Mitmachbox::PublicSurveyService.call(@projekt_phase)

    if survey.blank? || survey["state"] != "open"
      return redirect_to(footer_path, alert: mitmachbox_t("closed"))
    end

    # Resolved again, never taken raw: the form posts the language it showed,
    # but a stale form or a tampered value must not reach the platform.
    @form_language = Mitmachbox::FormLanguage.resolve(
      requested: params[:language], locale: I18n.locale, languages: survey["languages"]
    )
    @keep_form_language = survey["languages"].present?

    if @projekt_phase.answered_by?(current_user, survey["version_id"])
      return redirect_to(footer_path, notice: mitmachbox_t("already_answered"))
    end

    survey = Mitmachbox::VisitOrder.apply(survey, session)
    path = Mitmachbox::SurveyPath.new(survey["questions"])
    answers = path.on_path(submitted_answers(survey))

    if missing_required_questions(survey, answers, path).any?
      return keep_answers("missing_required", answers)
    end

    if answers.empty?
      return redirect_to(footer_path, alert: mitmachbox_t("no_answers"))
    end

    access_code = nil
    if survey["duplicate_protection"] == "codes"
      access_code = params[:access_code].to_s.gsub(/\s/, "")
      return keep_answers("access_code_required", answers) if access_code.empty?
      return keep_answers("access_code_throttled", answers) if access_code_throttle.blocked?
    end

    submit(survey, answers, access_code)
  end

  private

    def submit(survey, answers, access_code)
      status = Mitmachbox::SubmitWebResponseService.call(
        projekt_phase: @projekt_phase,
        user: current_user,
        survey_version_id: survey["version_id"],
        answers: answers,
        access_code: access_code,
        duplicate_protection: survey["duplicate_protection"],
        language: @form_language,
        client_digest: Mitmachbox::WebDigest.for(request.remote_ip, request.user_agent)
      )

      thanks = status == "not_counted" ? "thank_you_not_counted" : "thank_you"
      redirect_to footer_path, notice: mitmachbox_t(thanks)
    rescue Mitmachbox::Error => e
      if access_code && ACCESS_CODE_REFUSALS.include?(e.api_code)
        access_code_throttle.record_failure!
        return keep_answers("access_code_invalid", answers)
      end
      # Anything else (a timeout, a new version or a closed survey since the
      # form was cached, a code demanded where the cached survey had none):
      # fetch the survey afresh for the next render and keep the answers, so
      # sending again is one click.
      Mitmachbox::PublicSurveyService.expire!(@projekt_phase.mitmachbox_survey_id)
      keep_answers(SUBMIT_REFUSALS.fetch(e.api_code, "submit_failed"), answers)
    end

    # Back to the form with the answers kept (read once by the footer, see
    # PagesController#set_mitmachbox_phase_footer_tab_variables).
    def keep_answers(key, answers)
      session[:mitmachbox_draft] = draft(answers)
      redirect_to footer_path, alert: mitmachbox_t(key)
    end

    def draft(answers)
      budget = DRAFT_TEXT_BYTES
      texts = {}
      answers.each do |answer|
        next if answer[:text].blank?

        size = answer[:text].to_json.bytesize
        next if size > budget

        budget -= size
        texts[answer[:option_id].to_s] = answer[:text]
      end

      {
        "phase_id" => @projekt_phase.id,
        "answers" => answers.group_by { |answer| answer[:question_id].to_s }
                            .transform_values { |group| group.map { |answer| answer[:option_id] } },
        "texts" => texts
      }
    end

    def access_code_throttle
      @access_code_throttle ||= Mitmachbox::AccessCodeThrottle.new(session: session, ip: request.remote_ip)
    end

    def establish_guest_session!
      guest_key = "guest_#{SecureRandom.uuid}"
      guest = initialize_guest_user(guest_key)
      return unless guest.save

      session[:guest_user_id] = guest_key
      @guest_user = guest
    end

    # Back to the form, in the language it was answered in (only when the
    # survey has extra languages, so a plain form keeps its plain link).
    def footer_path
      extras = { projekt_phase_id: @projekt_phase.id, anchor: "projekt-footer" }
      extras[:mitmachbox_lang] = @form_language if @keep_form_language

      page_path(@projekt_phase.projekt.page.slug, **extras)
    end

    def mitmachbox_t(key)
      t("custom.projekt_phases.mitmachbox_phase.#{key}")
    end

    def submitted_answers(survey)
      submitted = params[:mitmachbox_answers]
      return [] unless submitted.respond_to?(:each_pair)

      survey["questions"].flat_map do |question|
        valid_ids = question["options"].map { |option| option["id"] }
        option_ids = scalar_ids(submitted[question["id"].to_s]) & valid_ids
        option_ids = option_ids.first(1) unless question["question_type"] == "multiple_choice"

        option_ids.map { |option_id| with_text(question, { question_id: question["id"], option_id: option_id }) }
      end
    end

    # The text of a chosen open-answer option, trimmed and cut to the
    # platform's OpenAnswer::TEXT_MAX; texts on any other option are dropped,
    # an empty one sends no text (the choice still counts).
    def with_text(question, answer)
      option = question["options"].find { |candidate| candidate["id"] == answer[:option_id] }
      return answer unless option["open_answer"]

      texts = params[:mitmachbox_open_answers]
      raw = texts.respond_to?(:each_pair) ? texts[answer[:option_id].to_s] : nil
      return answer unless raw.is_a?(String)

      text = raw.gsub("\r\n", "\n").strip.first(Mitmachbox::OPEN_ANSWER_TEXT_MAX).strip
      text.empty? ? answer : answer.merge(text: text)
    end

    def scalar_ids(value)
      Array(value)
        .select { |entry| entry.is_a?(String) || entry.is_a?(Integer) }
        .reject(&:blank?)
        .map(&:to_i)
    end

    # A required question the run never reached cannot be missing: branching
    # routes past it, exactly as it does on the box.
    def missing_required_questions(survey, answers, path)
      answered = answers.map { |answer| answer[:question_id] }.uniq
      chosen = answers.group_by { |answer| answer[:question_id] }
                      .transform_values { |group| group.map { |answer| answer[:option_id] } }
      reached = path.reached_question_ids(chosen)

      survey["questions"].select do |question|
        question["required"] && reached.include?(question["id"]) &&
          answered.exclude?(question["id"])
      end
    end
end
