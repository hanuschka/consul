class Adm::Projekts::MitmachboxQuestionsController < Adm::Projekts::BaseController
  include Adm::Projekts::MitmachboxErrorHandling

  QUESTION_TYPES = %w[single_choice multiple_choice rating].freeze
  # Mirrors the platform's own cap, which mirrors the box's fixed survey size.
  MAX_QUESTIONS_PER_VERSION = 20

  before_action :set_projekt_phase
  before_action :authorize_phase
  before_action :set_survey_and_draft
  before_action :set_question, only: %i[edit update destroy move_up move_down]
  before_action :set_condition_sources, only: %i[new edit]

  def new
    @question = {}
    @breadcrumbs = breadcrumbs_for_action(t(".title"))
  end

  def create
    if @draft_detail["questions"].size >= MAX_QUESTIONS_PER_VERSION
      redirect_to survey_tab_path, alert: t("adm.projekts.mitmachbox.errors.max_questions_reached") and return
    end

    mitmachbox_client.questions.create(survey_id, draft_id, **question_params)

    redirect_to survey_tab_path, notice: t("adm.projekts.mitmachbox.questions.created")
  end

  def edit
    @breadcrumbs = breadcrumbs_for_action(t(".title"))
  end

  def update
    mitmachbox_client.questions.update(survey_id, draft_id, @question["id"], question_params)

    redirect_to survey_tab_path, notice: t("adm.projekts.mitmachbox.questions.updated")
  end

  def destroy
    mitmachbox_client.questions.delete(survey_id, draft_id, @question["id"])

    redirect_to survey_tab_path, notice: t("adm.projekts.mitmachbox.questions.destroyed")
  end

  def move_up
    reorder_question(-1)
  end

  def move_down
    reorder_question(1)
  end

  def reorder
    question_ids = Array(params[:tree]).map { |item| item[:id].to_s }
    draft_question_ids = @draft_detail["questions"].map { |question| question["id"].to_s }

    if question_ids.sort != draft_question_ids.sort
      flash[:alert] = t("adm.projekts.mitmachbox.errors.stale_order")
      head :unprocessable_entity and return
    end

    mitmachbox_client.questions.reorder(survey_id, draft_id, question_ids: question_ids.map(&:to_i))
    head :ok
  rescue Mitmachbox::Error => e
    flash[:alert] = mitmachbox_error_message(e)
    head :unprocessable_entity
  end

  private

    def set_projekt_phase
      @projekt_phase = ProjektPhase.find(params[:phase_id])
    end

    def authorize_phase
      authorize @projekt_phase, :update?, policy_class: Adm::Projekts::ProjektPhasePolicy
    end

    def set_survey_and_draft
      unless Mitmachbox.configured? && @projekt_phase.remote_survey_created?
        redirect_to survey_tab_path and return
      end

      @survey = mitmachbox_client.surveys.find(@projekt_phase.mitmachbox_survey_id)

      if @survey["draft_version"].blank?
        redirect_to survey_tab_path, alert: t("adm.projekts.mitmachbox.errors.no_draft") and return
      end

      @draft_detail = mitmachbox_client.versions.find(survey_id, draft_id)
    end

    def set_question
      @question = @draft_detail["questions"].find { |question| question["id"].to_s == params[:id].to_s }

      if @question.blank?
        redirect_to survey_tab_path, alert: t("adm.projekts.mitmachbox.errors.not_found")
      end
    end

    def survey_id
      @survey["id"]
    end

    def draft_id
      @survey["draft_version"]["id"]
    end

    def survey_tab_path
      mitmachbox_questions_adm_projekts_phase_path(@projekt_phase)
    end

    def question_params
      permitted = params.require(:question).permit(:prompt, :question_type, :required,
                                                   :condition_question_id, condition_option_ids: [])
      question_type = permitted[:question_type].presence_in(QUESTION_TYPES) || "single_choice"

      {
        prompt: permitted[:prompt].to_s,
        question_type: question_type,
        required: permitted[:required] == "1",
        condition_option_ids: condition_option_ids(permitted)
      }
    end

    def condition_option_ids(permitted)
      source = @draft_detail["questions"].find do |question|
        question["id"].to_s == permitted[:condition_question_id].to_s
      end
      return [] if source.nil?

      allowed_ids = (source["options"] || []).map { |option| option["id"].to_s }
      Array(permitted[:condition_option_ids]).select { |id| allowed_ids.include?(id.to_s) }.map(&:to_i)
    end

    def set_condition_sources
      position = @question&.dig("position")

      @condition_sources = @draft_detail["questions"]
        .select { |question| question["question_type"] == "single_choice" }
        .select { |question| position.nil? || question["position"].to_i < position.to_i }
        .sort_by { |question| question["position"].to_i }
    end

    def reorder_question(offset)
      ordered_ids = @draft_detail["questions"].sort_by { |question| question["position"] }.map { |question| question["id"] }
      index = ordered_ids.index(@question["id"])
      target_index = index + offset

      if target_index.between?(0, ordered_ids.size - 1)
        ordered_ids[index], ordered_ids[target_index] = ordered_ids[target_index], ordered_ids[index]
        mitmachbox_client.questions.reorder(survey_id, draft_id, question_ids: ordered_ids)
      end

      redirect_to survey_tab_path
    end

    def breadcrumbs_for_action(action_title)
      [
        { name: @projekt_phase.projekt.page.title, url: phases_adm_projekts_projekt_path(@projekt_phase.projekt) },
        { name: @projekt_phase.title },
        { name: t("adm.projekts.phases.mitmachbox_questions.title"), url: survey_tab_path },
        { name: action_title }
      ]
    end
end
