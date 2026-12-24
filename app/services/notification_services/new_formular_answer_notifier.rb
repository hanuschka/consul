module NotificationServices
  # Tells the staff of a projekt that somebody submitted the form of one of its form phases.
  # Recipients opt in through "new form entries" in their account, like the other staff emails.
  class NewFormularAnswerNotifier < ApplicationService
    def initialize(formular_answer_id)
      @formular_answer = FormularAnswer.find(formular_answer_id)
      @projekt = @formular_answer.formular.projekt_phase.projekt
    end

    def call
      users_to_notify.each do |user|
        NotificationServiceMailer.new_formular_answer(user.id, @formular_answer.id).deliver_later
      end
    end

    private

      def users_to_notify
        [administrators, moderators, projekt_managers]
          .flatten.uniq(&:id)
          .reject { |user| user.id == @formular_answer.submitter_id || user.not_actual? }
      end

      def administrators
        User.joins(:administrator).where(adm_email_on_new_formular_answer: true).to_a
      end

      def moderators
        User.joins(:moderator).where(adm_email_on_new_formular_answer: true).to_a
      end

      def projekt_managers
        User.joins(projekt_manager: :projekt_manager_assignments)
          .where(adm_email_on_new_formular_answer: true)
          .where(projekt_manager_assignments: { projekt_id: @projekt.id })
          .where("projekt_manager_assignments.permissions @> ARRAY[?]::text[]", ["get_notifications"]).to_a
      end
  end
end
