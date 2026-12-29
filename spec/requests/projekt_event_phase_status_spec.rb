require "rails_helper"

describe "Status of an event phase on the projekt page" do
  include_context "with every process switched on"

  let(:projekt) { create(:projekt) }
  let(:phase) { ProjektPhase::EventPhase.create!(projekt: projekt, active: true) }

  around { |example| travel_to(Time.zone.local(2026, 12, 1, 12)) { example.run } }

  def projekt_page
    get page_path(projekt.page.slug)
    expect(response).to have_http_status(:ok)
    Capybara.string(response.body)
  end

  def phase_list_status
    projekt_page.find(:xpath, "//div[contains(@class, 'sidebar-projekt-phase-details')]" \
                              "[.//a[contains(@class, 'js-sidebar-phase-link')]]" \
                              "/span[contains(@class, 'sidebar-projekt-phase-duration')]").text.strip
  end

  def phase_head_date
    projekt_page.find("#footer-content .phase-head--meta").text.squish
  end

  def long_date(date)
    I18n.l(date, format: :long)
  end

  context "when its only event is over" do
    before do
      create(:projekt_event, projekt_phase: phase,
                             datetime: Time.zone.local(2026, 11, 27, 14),
                             end_datetime: Time.zone.local(2026, 11, 27, 16))
    end

    it "lists the phase as ended instead of running" do
      expect(phase_list_status).to eq I18n.t("custom.projekts.page.sidebar.phases.ended_on",
                                             date: long_date(Date.new(2026, 11, 27)))
    end

    it "shows the phase as finished on the day of that event in the head of the phase" do
      expect(phase_head_date).to include(I18n.t("custom.shared.dates.ends_on", date: long_date(Date.new(2026, 11, 27))))
      expect(phase_head_date).not_to include(I18n.t("custom.shared.dates.no_dates"))
    end
  end

  context "when an event is still ahead" do
    before do
      create(:projekt_event, projekt_phase: phase, datetime: Time.zone.local(2026, 11, 27, 14))
      create(:projekt_event, projekt_phase: phase, datetime: Time.zone.local(2026, 12, 20, 18))
    end

    it "lists the phase as running until that event" do
      expect(phase_list_status).to eq I18n.t("custom.projekts.page.sidebar.phases.running_until",
                                             date: long_date(Date.new(2026, 12, 20)))
    end

    it "shows the date of the coming event in the head of the phase" do
      expect(phase_head_date).to include(long_date(Date.new(2026, 12, 20)))
    end
  end

  context "without any event" do
    before { phase }

    it "still lists the phase as running and its head as ongoing" do
      expect(phase_list_status).to eq I18n.t("custom.projekts.page.sidebar.phases.running")
      expect(phase_head_date).to include(I18n.t("custom.shared.dates.no_dates"))
    end
  end
end
