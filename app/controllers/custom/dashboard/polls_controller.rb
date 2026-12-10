load Rails.root.join("app", "controllers", "dashboard", "polls_controller.rb")

class Dashboard::PollsController < Dashboard::BaseController
  def create
    @poll = Poll.new(poll_params.merge(author: current_user, related: proposal))
    @poll.projekt_phase_id = proposal.projekt_phase_id
    one_answer_per_question(@poll)

    if @poll.save
      redirect_to proposal_dashboard_polls_path(proposal), notice: t("flash.actions.create.poll")
    else
      render :new
    end
  end

  def update
    poll.assign_attributes(poll_params)
    one_answer_per_question(poll)

    respond_to do |format|
      if poll.save
        format.html do
          redirect_to proposal_dashboard_polls_path(proposal),
                      notice: t("flash.actions.update.poll")
        end

        format.json { head :no_content }
      else
        format.html { render :edit }
        format.json { render json: poll.errors.full_messages, status: :unprocessable_entity }
      end
    end
  end

  def allowed_params
    [:name, :starts_at, :ends_at, :description, :results_enabled, :projekt_phase_id,
      questions_attributes: question_attributes]
  end

  private

    # The form of an author asks for no kind of answer, and a question needs one
    # (Poll::Question validates it): a question of an author takes one answer.
    def one_answer_per_question(poll)
      poll.questions.each do |question|
        next if question.marked_for_destruction? || question.votation_type.present?

        question.build_votation_type(vote_type: "unique")
      end
    end
end
