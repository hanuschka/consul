class SmsDeliveryCount < ApplicationRecord
  def self.reserve(daily_limit:, monthly_limit:)
    today = Date.current
    insert({ day: today }, unique_by: :day)

    transaction do
      row = lock.find_by!(day: today)

      if row.deliveries >= daily_limit
        :daily
      elsif where(day: today.all_month).sum(:deliveries) >= monthly_limit
        :monthly
      else
        row.increment!(:deliveries)
        nil
      end
    end
  end

  def self.claim_limit_report
    where(day: Date.current, limit_reported_at: nil).update_all(limit_reported_at: Time.current) == 1
  end
end
