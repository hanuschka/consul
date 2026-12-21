require "rails_helper"

describe ModalNotification do
  describe ".current" do
    def notice(active_from: nil, active_to: nil)
      ModalNotification.create!(active_from: active_from, active_to: active_to, html_content: "<p>Hinweis</p>")
    end

    it "shows a notice without dates" do
      undated = notice

      expect(ModalNotification.current).to eq undated
    end

    it "treats a missing date as an open end of the period" do
      notice(active_from: 1.day.from_now.to_date)
      notice(active_to: 1.day.ago.to_date)
      covering_today = notice(active_to: Date.current)

      expect(ModalNotification.current).to eq covering_today

      covering_today.update!(active_to: nil, active_from: Date.current)

      expect(ModalNotification.current).to eq covering_today
    end
  end
end
