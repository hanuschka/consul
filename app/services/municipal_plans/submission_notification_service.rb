module MunicipalPlans
  # Handing a Vorhaben in is a notification, not a state: everyone who may release it, the
  # administrators and the officers with management rights, is told by mail that something
  # is waiting, and releases it from the administration area.
  class SubmissionNotificationService < ApplicationService
    def initialize(municipal_plan)
      @municipal_plan = municipal_plan
    end

    def call
      recipients.each do |user|
        MunicipalPlanMailer.submitted_for_release(municipal_plan, user).deliver_later
      end
    end

    private

      attr_reader :municipal_plan

      def recipients
        administrators = Administrator.with_user.includes(:user).map(&:user)
        managers = MunicipalPlan::Officer.where(manage_all: true).includes(:user).map(&:user)

        (administrators + managers).compact.uniq(&:id).select { |user| user.email.present? }
      end
  end
end
