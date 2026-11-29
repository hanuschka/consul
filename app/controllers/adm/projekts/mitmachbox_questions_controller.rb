class Adm::Projekts::MitmachboxQuestionsController < Adm::Projekts::BaseController
  include Adm::Projekts::MitmachboxErrorHandling
  include Adm::Projekts::MitmachboxWorkingVersion

  QUESTION_TYPES = %w[single_choice multiple_choice rating].freeze
  # Mirrors the platform's own cap, which mirrors the box's fixed survey size.
  MAX_QUESTIONS_PER_VERSION = 20
  # The platform's demographic building blocks and the two forms of address.
  BUILDING_BLOCKS = %w[age gender occupation].freeze
  BLOCK_ADDRESSES = %w[sie du].freeze

  before_action :set_projekt_phase
  before_action :authorize_phase
  before_action :require_remote_survey
  before_action :load_working_version
  before_action :validate_block_request, only: :insert_block
  before_action :ensure_draft!, only: %i[create update destroy move_up move_down insert_block]
  before_action :set_question, only: %i[edit update destroy move_up move_down]
  before_action :set_condition_sources, only: %i[new edit]

  def new
    @question = {}
    @breadcrumbs = breadcrumbs_for_action(t(".title"))
  end

  def create
    if version_questions(@working_detail).size >= MAX_QUESTIONS_PER_VERSION
      redirect_to questions_tab_path, alert: t("adm.projekts.mitmachbox.errors.max_questions_reached") and return
    end

    mitmachbox_client.questions.create(survey_id, draft_id, **question_params)

    redirect_to questions_tab_path, notice: t("adm.projekts.mitmachbox.questions.created")
  end

  def insert_block
    mitmachbox_client.questions.insert_block(survey_id, draft_id,
                                             building_block: params[:building_block],
                                             address: params[:address])

    redirect_to questions_tab_path, notice: t("adm.projekts.mitmachbox.questions.block_inserted")
  end

  def edit
    @breadcrumbs = breadcrumbs_for_action(t(".title"))
  end

  def update
    mitmachbox_client.questions.update(survey_id, draft_id, @question["id"], question_params)

    redirect_to questions_tab_path, notice: t("adm.projekts.mitmachbox.questions.updated")
  end

  def destroy
    mitmachbox_client.questions.delete(survey_id, draft_id, @question["id"])

    redirect_to questions_tab_path, notice: t("adm.projekts.mitmachbox.questions.destroyed")
  end

  def move_up
    reorder_question(-1)
  end

  def move_down
    reorder_question(1)
  end

  # The tree carries the ids of the version the page showed; after a fork they
  # are translated into the draft's ids before the comparison.
  def reorder
    ensure_draft!
    question_ids = Array(params[:tree]).map { |item| remap_question_id(item[:id]) }
    draft_question_ids = version_questions(@working_detail).map { |question| question["id"] }

    if question_ids.include?(nil) || question_ids.map(&:to_s).sort != draft_question_ids.map(&:to_s).sort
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

    def require_remote_survey
      unless Mitmachbox.configured? && @projekt_phase.remote_survey_created?
        redirect_to questions_tab_path
      end
    end

    # Runs before the draft fork, so a bad request neither forks nor calls
    # the platform.
    def validate_block_request
      unless params[:building_block].to_s.in?(BUILDING_BLOCKS) && params[:address].to_s.in?(BLOCK_ADDRESSES)
        redirect_to questions_tab_path, alert: t("adm.projekts.mitmachbox.errors.invalid_block") and return
      end

      if version_questions(@working_detail).size >= MAX_QUESTIONS_PER_VERSION
        redirect_to questions_tab_path, alert: t("adm.projekts.mitmachbox.errors.max_questions_reached")
      end
    end

    def set_question
      @question = resolve_question(params[:id])
      redirect_stale_reference if @question.blank?
    end

    def question_params
      permitted = params.require(:question).permit(:prompt, :question_type, :required,
                                                   :random_position, :random_options,
                                                   :condition_question_id, condition_option_ids: [])
      question_type = effective_question_type(permitted)

      {
        required: permitted[:required] == "1",
        condition_option_ids: condition_option_ids(permitted)
      }.merge(text_params(permitted, question_type)).merge(random_order_params(permitted, question_type))
    end

    # The wording and the type of a comparison question are disabled in the
    # form and not submitted; then they are not sent either (a blank prompt
    # would read as a change).
    def text_params(permitted, question_type)
      fields = {}
      fields[:prompt] = permitted[:prompt].to_s unless comparison_locked? && !permitted.key?(:prompt)
      fields[:question_type] = question_type unless comparison_locked? && !permitted.key?(:question_type)
      fields
    end

    def effective_question_type(permitted)
      submitted = permitted[:question_type].presence_in(QUESTION_TYPES)
      return submitted if submitted
      return @question["question_type"] if comparison_locked? && !permitted.key?(:question_type)

      "single_choice"
    end

    def comparison_locked?
      @question&.dig("comparison_locked") == true
    end

    # A rating is a fixed scale, so its points are never shuffled. A
    # demographic question has no random position (the platform refuses it),
    # and its form has no such checkbox, so the stored value stays as it is.
    def random_order_params(permitted, question_type)
      flags = { random_options: question_type != "rating" && permitted[:random_options] == "1" }
      return flags if @question&.dig("demographic")

      flags.merge(random_position: permitted[:random_position] == "1")
    end

    def mitmachbox_error_redirect_path
      questions_tab_path
    end

    # Only options of the chosen question pass; ids of the version the form
    # was built from are translated into the working version's.
    def condition_option_ids(permitted)
      source_id = permitted[:condition_question_id]
      return [] if source_id.blank?

      remap_question_id!(source_id)
      Array(permitted[:condition_option_ids]).filter_map { |id| remap_option_id(source_id, id) }
    end

    def set_condition_sources
      position = @question&.dig("position")

      @condition_sources = version_questions(@working_detail)
        .select { |question| question["question_type"] == "single_choice" }
        .select { |question| position.nil? || question["position"].to_i < position.to_i }
        .sort_by { |question| question["position"].to_i }
    end

    def reorder_question(offset)
      ordered_ids = version_questions(@working_detail).sort_by { |question| question["position"] }
                                                      .map { |question| question["id"] }
      index = ordered_ids.index(@question["id"])
      target_index = index + offset

      if target_index.between?(0, ordered_ids.size - 1)
        ordered_ids[index], ordered_ids[target_index] = ordered_ids[target_index], ordered_ids[index]
        mitmachbox_client.questions.reorder(survey_id, draft_id, question_ids: ordered_ids)
      end

      redirect_to questions_tab_path
    end

    def breadcrumbs_for_action(action_title)
      [
        { name: @projekt_phase.projekt.page.title, url: phases_adm_projekts_projekt_path(@projekt_phase.projekt) },
        { name: @projekt_phase.title },
        { name: t("adm.projekts.phases.mitmachbox_questions.title"), url: questions_tab_path },
        { name: action_title }
      ]
    end
end
