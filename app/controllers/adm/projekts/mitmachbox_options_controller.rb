class Adm::Projekts::MitmachboxOptionsController < Adm::Projekts::BaseController
  include Adm::Projekts::MitmachboxErrorHandling
  include Adm::Projekts::MitmachboxWorkingVersion

  MAX_OPTIONS_PER_QUESTION = 5
  END_OF_SURVEY = "end".freeze

  before_action :set_projekt_phase
  before_action :authorize_phase
  before_action :require_remote_survey
  before_action :load_working_version
  before_action :ensure_draft!, only: %i[create update destroy]
  before_action :set_question
  before_action :set_option, only: %i[edit update destroy]
  before_action :refuse_new_option_on_comparison_question, only: :new

  helper_method :branchable_question?, :follow_up_choices, :current_follow_up, :option_form_submittable?

  def new
    @option = {}
    @breadcrumbs = breadcrumbs_for_action(t(".title"))
  end

  def create
    if @question["options"].size >= MAX_OPTIONS_PER_QUESTION
      redirect_to question_path, alert: t("adm.projekts.mitmachbox.errors.max_options_reached") and return
    end

    mitmachbox_client.options.create(survey_id, draft_id, @question["id"], **option_params)

    redirect_to question_path, notice: t("adm.projekts.mitmachbox.options.created")
  end

  def edit
    @breadcrumbs = breadcrumbs_for_action(t(".title"))
  end

  def update
    attributes = option_params
    mitmachbox_client.options.update(survey_id, draft_id, @question["id"], @option["id"], attributes) if attributes.any?

    redirect_to question_path, notice: t("adm.projekts.mitmachbox.options.updated")
  end

  def destroy
    mitmachbox_client.options.delete(survey_id, draft_id, @question["id"], @option["id"])

    redirect_to question_path, notice: t("adm.projekts.mitmachbox.options.destroyed")
  end

  private

    def set_projekt_phase
      @projekt_phase = ProjektPhase.find(params[:phase_id])
    end

    def authorize_phase
      authorize @projekt_phase, :update?, policy_class: Adm::Projekts::ProjektPhasePolicy
    end

    def require_remote_survey
      unless Mitmachbox.configured? && @projekt_phase.remote_survey_created?
        redirect_to questions_tab_path
      end
    end

    def set_question
      @question = resolve_question(params[:mitmachbox_question_id])
      redirect_stale_reference if @question.blank?
    end

    def set_option
      @option = resolve_option(params[:mitmachbox_question_id], params[:id])
      redirect_stale_reference if @option.blank?
    end

    def question_path
      edit_adm_projekts_phase_mitmachbox_question_path(@projekt_phase, @question["id"])
    end

    def option_params
      # The form of a locked rating has nothing left to submit, so no option
      # param arrives; that is not a bad request.
      source = comparison_locked? ? params.fetch(:option, {}) : params.require(:option)
      permitted = source.permit(:label, :value, :follow_up, :open_answer)

      text_params(permitted)
        .merge(branch_params(permitted[:follow_up]))
        .merge(open_answer_params(permitted[:open_answer]))
    end

    # The label and the point of a comparison question's option are disabled in
    # the form and not submitted; then they are not sent either (a blank would
    # read as a change).
    def text_params(permitted)
      fields = {}
      fields[:label] = permitted[:label].to_s unless comparison_locked? && !permitted.key?(:label)
      fields[:value] = permitted[:value].presence&.to_i unless comparison_locked? && !permitted.key?(:value)
      fields
    end

    # The option form has something to submit unless it belongs to a comparison
    # rating: there label and point are locked, and a rating has neither a
    # follow-up nor a free-text choice.
    def option_form_submittable?
      !comparison_locked? || @question["question_type"] != "rating"
    end

    # The platform refuses a new answer on a comparison question; the form is
    # not offered either.
    def refuse_new_option_on_comparison_question
      return unless comparison_locked?

      redirect_to question_path, alert: t("adm.projekts.phases.mitmachbox_questions.comparison_locked.note")
    end

    # A rating is a scale of fixed points; there is no "something else" on it.
    def open_answer_params(open_answer)
      return {} if @question["question_type"] == "rating"

      { open_answer: open_answer == "1" }
    end

    def mitmachbox_error_redirect_path
      questions_tab_path
    end

    # Only single_choice picks exactly one option, so only there is the
    # follow-up unambiguous — the API rejects the fields on any other type.
    def branch_params(follow_up)
      return {} unless branchable_question?

      case follow_up.to_s
      when "" then { next_question_id: nil, ends_survey: false }
      when END_OF_SURVEY then { next_question_id: nil, ends_survey: true }
      else { next_question_id: remap_question_id!(follow_up), ends_survey: false }
      end
    end

    def branchable_question?
      @question["question_type"] == "single_choice"
    end

    # A follow-up always lies later in the order, so the run cannot loop back.
    # Each choice carries its number like the display condition, and a note
    # when its own display condition can never hold after this answer.
    def follow_up_choices
      ordered = version_questions(@working_detail).sort_by { |question| question["position"].to_i }
      path = Mitmachbox::SurveyPath.new(ordered)

      ordered.each_with_index.filter_map do |question, index|
        next unless question["position"].to_i > @question["position"].to_i

        [follow_up_choice_label(question, index + 1, path), question["id"]]
      end
    end

    def follow_up_choice_label(question, number, path)
      scope = "adm.projekts.mitmachbox.options"
      label = t("#{scope}.follow_up_choice", number: number, prompt: question["prompt"])
      branch = { "id" => @option["id"], "next_question_id" => question["id"] }
      return label unless path.unreachable_target?(@question["id"], branch)

      t("#{scope}.follow_up_choice_unreachable", choice: label)
    end

    def current_follow_up
      return END_OF_SURVEY if @option["ends_survey"]

      @option["next_question_id"]
    end

    def breadcrumbs_for_action(action_title)
      [
        { name: @projekt_phase.projekt.page.title, url: phases_adm_projekts_projekt_path(@projekt_phase.projekt) },
        { name: @projekt_phase.title },
        { name: t("adm.projekts.phases.mitmachbox_questions.title"), url: questions_tab_path },
        { name: @question["prompt"], url: question_path },
        { name: action_title }
      ]
    end
end
