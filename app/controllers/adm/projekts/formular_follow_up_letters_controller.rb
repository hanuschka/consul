class Adm::Projekts::FormularFollowUpLettersController < Adm::Projekts::BaseController
  RECIPIENTS_PER_PAGE = 50

  before_action :set_projekt_phase
  before_action :set_formular
  before_action :set_letter, only: %i[edit update destroy send_emails]

  def create
    @letter = @formular.formular_follow_up_letters.new
    authorize [:adm, :projekts, @letter], policy_class: Adm::Projekts::FormularFollowUpLetterPolicy

    @letter.save!
    redirect_to edit_adm_projekts_phase_formular_follow_up_letter_path(@projekt_phase, @letter), notice: t(".success")
  end

  def edit
    authorize [:adm, :projekts, @letter], policy_class: Adm::Projekts::FormularFollowUpLetterPolicy

    load_recipient_choice
    @breadcrumbs = breadcrumbs_for_action(t(".title"))
  end

  def update
    authorize [:adm, :projekts, @letter], policy_class: Adm::Projekts::FormularFollowUpLetterPolicy

    if @letter.update(letter_params)
      FormularFollowUpLetters::UpdateRecipientsService.call(@letter, **recipient_choice)
      FormularFollowUpLetters::RefreshDraftRecipientEmailsService.call(@formular)

      redirect_after_update
    else
      load_recipient_choice
      @breadcrumbs = breadcrumbs_for_action(t("adm.projekts.formular_follow_up_letters.edit.title"))
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    authorize [:adm, :projekts, @letter], policy_class: Adm::Projekts::FormularFollowUpLetterPolicy

    @letter.destroy!
    redirect_to formular_follow_up_emails_adm_projekts_phase_path(@projekt_phase), notice: t(".success")
  end

  def send_emails
    authorize [:adm, :projekts, @letter], policy_class: Adm::Projekts::FormularFollowUpLetterPolicy

    result = FormularFollowUpLetters::SendService.call(@letter)
    letters_path = formular_follow_up_emails_adm_projekts_phase_path(@projekt_phase)

    if result.success?
      count = result.data[:recipients_count]

      redirect_to letters_path, notice: t("adm.projekts.formular_follow_up_letters.send_emails.success", count: count)
    else
      redirect_to letters_path, alert: t("adm.projekts.formular_follow_up_letters.undeliverable_reasons.#{result.error}")
    end
  end

  private

    def set_projekt_phase
      @projekt_phase = ProjektPhase.find(params[:phase_id])
    end

    def set_formular
      @formular = @projekt_phase.formular
    end

    def set_letter
      @letter = @formular.formular_follow_up_letters.find(params[:id])
    end

    def load_recipient_choice
      @formular_fields = @formular.formular_fields
      @pagy, @formular_answers = pagy(@formular.formular_answers.order(:id),
                                      limit: RECIPIENTS_PER_PAGE, raise_range_error: request.get?)
      @selected_answer_ids =
        @letter.recipients
          .where(formular_answer_id: @formular_answers.map(&:id))
          .pluck(:formular_answer_id)
          .to_set
      @selected_count = @letter.recipients.count
      @confirmation_email_field = @formular.confirmation_email_field
    end

    def letter_params
      params.require(:formular_follow_up_letter).permit(:subject, :body, :show_follow_up_button)
    end

    def recipient_choice
      all_answers = @formular.formular_answers.select(:id)

      case params[:recipient_selection]
      when "all"
        { shown_answer_ids: all_answers, chosen_answer_ids: all_answers }
      when "none"
        { shown_answer_ids: all_answers, chosen_answer_ids: [] }
      else
        page_choice = params.require(:formular_follow_up_letter).permit(shown_answer_ids: [], chosen_answer_ids: [])

        { shown_answer_ids: page_choice[:shown_answer_ids] || [], chosen_answer_ids: page_choice[:chosen_answer_ids] || [] }
      end
    end

    def redirect_after_update
      page = Integer(params[:page], exception: false)

      if page&.positive?
        redirect_to edit_adm_projekts_phase_formular_follow_up_letter_path(@projekt_phase, @letter, page: page)
      elsif params[:recipient_selection].present?
        redirect_to edit_adm_projekts_phase_formular_follow_up_letter_path(@projekt_phase, @letter)
      else
        redirect_to formular_follow_up_emails_adm_projekts_phase_path(@projekt_phase), notice: t("adm.projekts.formular_follow_up_letters.update.success")
      end
    end

    def breadcrumbs_for_action(action_title)
      [
        { name: @projekt_phase.projekt.page.title, url: phases_adm_projekts_projekt_path(@projekt_phase.projekt) },
        { name: @projekt_phase.title },
        { name: t("adm.projekts.phases.formular_follow_up_emails.title"), url: formular_follow_up_emails_adm_projekts_phase_path(@projekt_phase) },
        { name: action_title }
      ]
    end
end
