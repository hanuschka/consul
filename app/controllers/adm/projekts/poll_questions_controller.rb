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
    @matrix_setup = Polls::MatrixSetup.new if matrix_offered?

    authorize [:adm, :projekts, @question], :create?, policy_class: Adm::Projekts::PollQuestionPolicy
    set_context_sources
    @title = if params[:parent_question_id].present?
                t(".nested_title")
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
      @matrix_setup ||= Polls::MatrixSetup.new if matrix_offered?
      @title = t("title", scope: "adm.projekts.poll_questions.new")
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
    @matrix_setup = Polls::MatrixSetup.from(@question) if @question.matrix_question?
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
      regenerate_contexted_clones_for(@question)

      redirect_path = if @question.parent_question.present?
                        adm_projekts_phase_poll_question_path(@projekt_phase, @question.parent_question)
                      else
                        poll_questions_adm_projekts_phase_path(@projekt_phase)
                      end
      redirect_to redirect_path, notice: t("adm.attribute.update.success")
    else
      set_context_sources
      @matrix_setup ||= Polls::MatrixSetup.from(@question) if @question.matrix_question?
      @title = edit_title
      @breadcrumbs = breadcrumbs_for_action(@title)
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    authorize [:adm, :projekts, @question], :destroy?, policy_class: Adm::Projekts::PollQuestionPolicy

    redirect_path =
      if @question.parent_question.present?
        adm_projekts_phase_poll_question_path(@projekt_phase, @question.parent_question)
      else
        poll_questions_adm_projekts_phase_path(@projekt_phase)
      end

    dependents = @question.context_dependents_blocking_deletion.to_a

    if dependents.any?
      redirect_to redirect_path, flash: { error: context_in_use_message(dependents) }
      return
    end

    ActiveRecord::Base.transaction do
      @question.release_context_references!
      @question.destroy!
    end

    regenerate_contexted_clones_for(@question.parent_question)

    redirect_to redirect_path, notice: t(".success")
  end

  def order_questions
    authorize [:adm, :projekts, @poll], :update?
    ordered_ids = params[:tree].map { |item| item[:id] }
    ::Poll::Question.order_questions(ordered_ids)
    sub_questions = @poll.questions.where(id: ordered_ids).where.not(parent_question_id: nil)
    regenerate_contexted_clones_for(*sub_questions)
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
        :randomize_position,
        :contextualize_by_poll_question_id,
        votation_type_attributes: [
          :id, :vote_type, :max_votes, :max_votes_per_answer,
          :show_hint_callout, :min_rating_scale_label, :max_rating_scale_label
        ],
        map_location_attributes: map_location_attributes
      )
    end

    def matrix_offered?
      !@question.bundle_question? && params[:bundle_question] != "true"
    end

    def matrix_setup
      return if params[:matrix_setup].blank?
      return unless @question.matrix_question?

      Polls::MatrixSetup.new(
        params.require(:matrix_setup).permit(:rows, :answers, :vote_type, :max_votes, :mandatory)
      )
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

    def context_in_use_message(dependents)
      t("adm.projekts.poll_questions.destroy.context_in_use",
        count: dependents.size,
        questions: dependents.map { |question| "„#{question.title}“" }.to_sentence,
        field: ::Poll::Question.human_attribute_name(:contextualize_by_poll_question_id),
        none: t("adm.projekts.poll_questions.form.no_contextualization"))
    end

    def edit_title
      if @question.parent_question.present?
        t("adm.projekts.poll_questions.edit.nested_title")
      elsif @question.matrix_question?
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
