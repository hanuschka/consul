require "rails_helper"

# The tab "Boxen & Zeitplan": the table of the boxes of the organization with
# battery and firmware, the serial linking to the box page.
describe "Adm Mitmachbox deployments tab", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt_phase) { create(:mitmachbox_phase) }

  let(:device) do
    { "id" => 5, "serial" => "MMB-V2-0007", "status" => "assigned", "last_synced_at" => "2026-11-26T09:30:00Z",
      "battery_percent" => 78.0, "firmware_version" => "2.1.0", "capabilities" => %w[schedule wifi],
      "firmware_update" => { "state" => "idle", "target_version" => "2.2.0" } }
  end
  let(:assignment) do
    { "id" => 42, "device" => device, "status" => "active", "battery_days" => 34,
      "starts_at" => "2026-11-01T00:00:00Z", "ends_at" => "2026-12-31T00:00:00Z" }
  end
  let(:assignments_list) { [assignment] }

  let(:assignments) do
    instance_double(Mitmachbox::Resources::Assignments,
                    list: { "data" => assignments_list, "meta" => { "total_pages" => 1 } })
  end
  let(:deployments) do
    instance_double(Mitmachbox::Resources::Deployments, list: { "data" => [], "meta" => { "total_pages" => 1 } })
  end
  let(:client) { instance_double(Mitmachbox::Client, assignments: assignments, deployments: deployments) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  def tab
    get mitmachbox_deployments_adm_projekts_phase_path(projekt_phase)
    Capybara.string(response.body)
  end

  def t_tab(key)
    I18n.t("adm.projekts.phases.mitmachbox_deployments.#{key}", locale: :de)
  end

  it "adds the columns battery and firmware" do
    body = tab

    expect(body).to have_css "th", text: t_tab("assignment_table.battery")
    expect(body).to have_css "th", text: t_tab("assignment_table.firmware")
  end

  it "shows the battery with its forecast and the firmware line of each box" do
    body = tab

    expect(body).to have_text "78 %"
    expect(body).to have_text "reicht ca. 34 Tage"
    expect(body.find("td[data-field='firmware']")).to have_text "2.1.0 · Update wartet"
  end

  it "links the serial to the box page of this phase" do
    body = tab

    expect(body).to have_link "MMB-V2-0007", href: adm_projekts_phase_mitmachbox_box_path(projekt_phase, 42)
  end

  it "shows a dash and no forecast when the platform sends no battery data" do
    device["battery_percent"] = nil
    assignment.delete("battery_days")

    body = tab

    expect(body).to have_text I18n.t("adm.projekts.mitmachbox.boxes.battery.none", locale: :de)
    expect(body).not_to have_text "reicht ca."
  end

  it "marks a low battery" do
    device["battery_percent"] = 12.0

    expect(tab).to have_css ".kern-badge--danger", text: "12 % · bitte laden"
  end

  it "shows the firmware of a legacy box without a version" do
    device["firmware_version"] = nil
    device["firmware_update"] = { "state" => nil, "target_version" => nil }

    expect(tab).to have_text I18n.t("adm.projekts.mitmachbox.boxes.firmware.unknown", locale: :de)
  end

  describe "the table of the boxes" do
    it "translates the device status of the platform" do
      device["status"] = "loaned"

      cell = tab.find("td[data-field='device_status']")

      expect(cell).to have_css ".kern-badge", text: "Ausgeliehen"
      expect(cell).not_to have_text "loaned"
    end

    it "lets the columns be switched, with firmware and device status off by default" do
      selector = tab.find("[data-controller='adm-column-selector']")

      expect(selector["data-adm-column-selector-defaults-value"]).to eq "window,last_synced_at,battery,survey"
      expect(selector).to have_css "th[data-field='firmware']"
      expect(selector).to have_css "th[data-field='device_status']"
    end

    it "shows the last sync with date and time in Berlin" do
      expect(tab.find("td[data-field='last_synced_at']")).to have_text "26.11.2026, 10:30"
    end

    it "shows the loan period with dates" do
      expect(tab.find("td[data-field='window']")).to have_text "seit 01.11.2026 bis 31.12.2026"
    end

    it "says when a box shows no survey and offers to assign it" do
      row = tab.find("tr[data-mitmachbox-assignment]")

      expect(row.find("td[data-field='survey']")).to have_text t_tab("showing_no_survey")
      expect(row).to have_css "a[href='#{new_adm_projekts_phase_mitmachbox_deployment_path(projekt_phase, assignment_id: 42)}'][aria-label='#{t_tab("deploy_button")}']"
    end
  end

  describe "the structure of the tab" do
    it "puts both sections on the level below the page title" do
      page = tab

      expect(page).to have_css "h2", text: t_tab("assignments_title")
      expect(page).to have_css "h2", text: t_tab("deployments_title")
      expect(page).to have_no_css "h3"
    end

    it "says how to start when the survey runs on no box" do
      expect(tab.find(".adm-empty-state")).to have_text t_tab("deployments_empty_how")
    end

    context "without boxes" do
      let(:assignments_list) { [] }

      it "does not point to a table that is not there" do
        expect(tab).to have_no_text t_tab("deployments_empty_how")
      end
    end
  end

  describe "what it asks the platform for" do
    let(:survey_id) { projekt_phase.mitmachbox_survey_id }
    let(:own) do
      { "id" => 1, "survey_id" => survey_id.to_i, "assignment_id" => 42, "status" => "ended",
        "location" => "Rathaus", "starts_at" => "2026-10-01T00:00:00Z", "ends_at" => "2026-10-31T00:00:00Z" }
    end
    let(:running) do
      { "id" => 2, "survey_id" => 99, "survey_title" => "Radwege", "assignment_id" => 42,
        "status" => "active", "starts_at" => "2026-11-01T00:00:00Z", "ends_at" => nil }
    end

    before do
      allow(deployments).to receive(:list) do |survey_id: nil, status: nil, **|
        data = if survey_id then [own]
               elsif status == "active" then [running]
               else []
               end
        { "data" => data, "meta" => { "total_pages" => 1 } }
      end
    end

    it "reads this survey's deployments and the running and upcoming ones, not the whole history" do
      body = tab

      expect(deployments).to have_received(:list).with(survey_id: survey_id, page: 1, per_page: 200)
      expect(deployments).to have_received(:list).with(status: "active", page: 1, per_page: 200)
      expect(deployments).to have_received(:list).with(status: "scheduled", page: 1, per_page: 200)
      expect(deployments).not_to have_received(:list).with(page: 1, per_page: 200)
      expect(body).to have_text "Rathaus"
      expect(body.find("tr[data-mitmachbox-assignment] td[data-field='survey']")).to have_text "Radwege"
    end
  end
end
