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
    expect(body).to have_text "Firmware 2.1.0 · Update wartet"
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
end
