require "rails_helper"

describe ProjektsHelper do
  describe "#breadcrumbs_links" do
    let(:projekt) { create(:projekt) }

    before { helper.singleton_class.define_method(:current_user) { nil } }

    it "is a navigation landmark on a page" do
      html = Capybara.string(helper.breadcrumbs_links(projekt, ">", false))

      expect(html).to have_css("nav.custom-breadcrumbs[aria-label] ol.breadcrumbs-list")
    end

    it "is no landmark inside a card, so a list carries not one navigation per card" do
      html = Capybara.string(helper.breadcrumbs_links(projekt, ">", false, landmark: false))

      expect(html).to have_css("div.custom-breadcrumbs ol.breadcrumbs-list")
      expect(html).not_to have_css("nav")
    end
  end

  describe "#format_budget_phase_duration" do
    let(:noon) { Time.zone.local(2027, 3, 10, 12, 0) }

    def words(key, **options)
      I18n.t("custom.shared.dates.#{key}", **options)
    end

    def duration(starts_at, ends_at)
      travel_to(noon) do
        helper.format_budget_phase_duration(Budget::Phase.new(starts_at: starts_at, ends_at: ends_at))
      end
    end

    it "names the time where the phase starts or ends today during the day" do
      expect(duration(noon - 2.days, noon + 2.hours)).to eq words("ends_today_at", time: "14:00")
      expect(duration(noon + 2.hours, noon + 2.days)).to eq words("starts_today_at", time: "14:00")
    end

    it "counts whole days for a phase with dates only" do
      midnight = noon.beginning_of_day

      expect(duration(midnight - 2.days, midnight + 1.day)).to eq words("ends_today")
      expect(duration(midnight - 2.days, midnight + 3.days)).to eq words("days_left", count: 3)
      expect(duration(midnight + 2.days, midnight + 3.days)).to eq words("starts_in_days", count: 2)
    end
  end
end
