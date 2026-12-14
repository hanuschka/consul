class Adm::Projekts::PollQuestionsController < Adm::Projekts::BaseController
  include Adm::ContextedClonesRegeneration
  include MapLocationAttributes

  before_action :set_projekt_phase
  before_action :set_poll
  before_action :set_question, only: %i[show edit update destroy]

  def new
    @question = Poll::Question.new(poll: @poll)
    @question.votation_type = VotationType.new
    @question.parent_question = Poll::Question.find(params[:parent_question_id]) if params[:parent_question_id].present?
    @question.matrix = params[:bundle_question] == "true" && params[:matrix] == "true"
    @matrix_setup = Polls::MatrixSetup.new if @question.matrix?

    authorize [:adm, :projekts, @question], :create?, policy_class: Adm::Projekts::PollQuestionPolicy
    set_context_sources
    @title = if params[:parent_question_id].present?
                t(".nested_title")
              elsif @question.matrix?
                t(".matrix_title")
              elsif params[:bundle_question] == "true"
                t(".bundle_title")
              else
                t(".title")
              end
    @breadcrumbs = breadcrumbs_for_action(@title)
  end

  def create
    @question = Poll::Question.new(question_params)
    @question.poll = @poll
    @question.author = current_user

    authorize [:adm, :projekts, @question], :create?, policy_class: Adm::Projekts::PollQuestionPolicy

    @question.votation_type ||= VotationType.new(vote_type: :unique)
    @question.given_order = @poll.questions.maximum(:given_order).to_i + 1
    @matrix_setup = matrix_setup

    if save_with_matrix { @question.save && (@matrix_setup.nil? || @matrix_setup.apply(@question)) }
      regenerate_contexted_clones_for(@question)

      redirect_path = if @question.parent_question.present?
                        adm_projekts_phase_poll_question_path(@projekt_phase, @question.parent_question)
                      else
                        adm_projekts_phase_poll_question_path(@projekt_phase, @question)
                      end
      redirect_to redirect_path
    else
      set_context_sources
      @title = t(@question.matrix? ? "matrix_title" : "title", scope: "adm.projekts.poll_questions.new")
      @breadcrumbs = breadcrumbs_for_action(@title)
      render :new, status: :unprocessable_entity
    end
  end

  def show
    authorize [:adm, :projekts, @question], :update?, policy_class: Adm::Projekts::PollQuestionPolicy

    respond_to do |format|
      format.html do
        @map_point_count = Poll::Answer::MapPoint.for_question([@question, *@question.contexted_variants]).count if @question.map_points?
        @breadcrumbs = breadcrumbs_for_action(@question.title)
      end

      format.geojson do
        if @question.map_points?
          send_data JSON.generate(Polls::MapPointsFeatureCollection.call(@question, export: true)),
                    filename: "poll-question-#{@question.id}-map-points-#{Time.zone.today}.geojson",
                    type: "application/geo+json"
        else
          head :not_found
        end
      end
    end
  end

  def edit
    authorize [:adm, :projekts, @question], :update?, policy_class: Adm::Projekts::PollQuestionPolicy
    set_context_sources
    @matrix_setup = Polls::MatrixSetup.from(@question) if @question.show_as_matrix?
    @title = edit_title
    @breadcrumbs = breadcrumbs_for_action(@title)
  end

  def update
    authorize [:adm, :projekts, @question], :update?, policy_class: Adm::Projekts::PollQuestionPolicy
    @matrix_setup = matrix_setup

    # The rows come first: whether the table is possible depends on them.
    saved = save_with_matrix do
      (@matrix_setup.nil? || @matrix_setup.apply(@question)) && @question.update(question_params)
    end

    if saved
      regenerate_contexted_clones_for(@question, *@matrix_setup&.contextualized_dependents)

      redirect_path = if @question.parent_question.present?
                        adm_projekts_phase_poll_question_path(@projekt_phase, @question.parent_question)
                      else
                        poll_questions_adm_projekts_phase_path(@projekt_phase)
                      end
      redirect_to redirect_path, notice: t("adm.attribute.update.success")
    else
      set_context_sources
      @matrix_setup ||= Polls::MatrixSetup.from(@question) if @question.show_as_matrix?
      @title = edit_title
      @breadcrumbs = breadcrumbs_for_action(@title)
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    authorize [:adm, :projekts, @question], :destroy?, policy_class: Adm::Projekts::PollQuestionPolicy

    @question.destroy!

    redirect_path =
      if @question.parent_question.present?
        adm_projekts_phase_poll_question_path(@projekt_phase, @question.parent_question)
      else
        poll_questions_adm_projekts_phase_path(@projekt_phase)
      end

    redirect_to redirect_path, notice: t(".success")
  end

  def order_questions
    authorize [:adm, :projekts, @poll], :update?
    ordered_ids = params[:tree].map { |item| item[:id] }
    ::Poll::Question.order_questions(ordered_ids)
    head :ok
  end

  private

    def set_projekt_phase
      @projekt_phase = ProjektPhase.find(params[:phase_id])
    end

    def set_poll
      @poll = @projekt_phase.poll
    end

    def set_question
      @question = @poll.questions.find(params[:id])
    end

    def set_context_sources
      @context_sources = @poll.questions
        .where.not(id: @question.id)
        .where(contextualize_by_poll_question_id: nil)
        .joins(:votation_type)
        .where(votation_types: { vote_type: :multiple })
    end

    def question_params
      params.require(:poll_question).permit(
        :poll_id,
        :title,
        :description,
        :intro,
        :proposal_id,
        :show_images,
        :parent_question_id,
        :bundle_question,
        :answer_mandatory,
        :randomize_answers,
        :answers_in_columns,
        :matrix,
        :randomize_position,
        :contextualize_by_poll_question_id,
        votation_type_attributes: [
          :id, :vote_type, :max_votes, :max_votes_per_answer,
          :show_hint_callout, :min_rating_scale_label, :max_rating_scale_label
        ],
        map_location_attributes: map_location_attributes
      )
    end

    # Rows and answers of a matrix question, only while the table is asked for.
    def matrix_setup
      return if params[:matrix_setup].blank?
      return unless @question.bundle_question? || param_true?(:bundle_question)
      return unless param_true?(:matrix)

      Polls::MatrixSetup.new(
        params.require(:matrix_setup).permit(:rows, :answers, :vote_type, :max_votes, :mandatory)
      )
    end

    def param_true?(name)
      ActiveModel::Type::Boolean.new.cast(params.dig(:poll_question, name)) || false
    end

    # The question and its rows are saved together or not at all.
    def save_with_matrix
      saved = false
      ActiveRecord::Base.transaction do
        saved = yield
        raise ActiveRecord::Rollback unless saved
      end
      saved
    end

    def edit_title
      if @question.parent_question.present?
        t("adm.projekts.poll_questions.edit.nested_title")
      elsif @question.show_as_matrix?
        t("adm.projekts.poll_questions.edit.matrix_title")
      elsif @question.bundle_question?
        t("adm.projekts.poll_questions.edit.bundle_title")
      else
        t("adm.projekts.poll_questions.edit.title")
      end
    end

    def breadcrumbs_for_action(action_title)
      [
        { name: @projekt_phase.projekt.page.title, url: phases_adm_projekts_projekt_path(@projekt_phase.projekt) },
        { name: @projekt_phase.title },
        { name: t("adm.projekts.phases.poll_questions.title"), url: poll_questions_adm_projekts_phase_path(@projekt_phase) },
        { name: action_title }
      ]
    end
end
