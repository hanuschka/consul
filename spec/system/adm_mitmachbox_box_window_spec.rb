require "rails_helper"

describe "The time window form of a Mitmachbox", type: :system do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:device) do
    { "id" => 5, "serial" => "MMB-V2-0007", "status" => "assigned", "capabilities" => %w[schedule wifi],
      "normal_sync_seconds" => 43_200, "next_sync_by" => nil }
  end
  let(:assignment) do
    { "id" => 42, "device" => device, "status" => "active", "starts_at" => "2026-11-01T00:00:00Z" }
  end
  let(:client) do
    assignments = instance_double(Mitmachbox::Resources::Assignments, find: assignment)
    deployments = instance_double(Mitmachbox::Resources::Deployments,
                                  list: { "data" => [], "meta" => { "total_pages" => 1 } })
    instance_double(Mitmachbox::Client, assignments: assignments, deployments: deployments)
  end

  before do
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
    visit new_adm_projekts_phase_mitmachbox_box_window_path(projekt_phase, 42)
  end

  it "shows the weekdays for a recurring window and the date for a one-off one" do
    expect(page).to have_field "Mo", type: "checkbox"
    expect(page).to have_no_field "Datum"

    choose "Einmalig"

    expect(page).to have_field "Datum"
    expect(page).to have_no_field "Mo", type: "checkbox"

    choose "Wiederkehrend"

    expect(page).to have_field "Mo", type: "checkbox"
    expect(page).to have_no_field "Datum"
  end
end
