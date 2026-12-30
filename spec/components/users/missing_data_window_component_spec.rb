require "rails_helper"

describe Users::MissingDataWindowComponent, type: :component do
  let(:keys) { "custom.account.missing_data" }
  let(:gate) { "custom.polls.detail.gate" }

  def render_with(fields, address_path: nil)
    render_inline(described_class.new(fields: fields, address_path: address_path))
  end

  it "is the window of a poll with a field for each missing thing" do
    render_with(%i[first_name last_name date_of_birth street_name street_number plz city_name])

    expect(page).to have_css("dialog.dt-poll-gate.js-poll-gate.-data#account-data-gate[aria-labelledby='account-data-gate-title']")
    expect(page).to have_css("h2#account-data-gate-title", text: I18n.t("#{keys}.window.title"))
    expect(page).to have_css(".dt-poll-gate--text", text: I18n.t("#{keys}.window.text"))
    expect(page).to have_css("form.js-poll-gate-form[action='/account/update_missing_data']")
    expect(page).to have_css("input[name='return_to'][value='/account']", visible: :all)
    expect(page.all("form label").map(&:text)).to eq [
      I18n.t("#{keys}.fields.first_name"), I18n.t("#{keys}.fields.last_name"), I18n.t("#{gate}.data.birth"),
      I18n.t("#{keys}.fields.street_name"), I18n.t("#{keys}.fields.street_number"),
      I18n.t("#{gate}.data.plz"), I18n.t("#{keys}.fields.city_name")
    ]
    expect(page.all("form input[type='text']").map { |input| input[:name] }).to eq %w[
      missing_data[first_name] missing_data[last_name] missing_data[birth_date] missing_data[street_name]
      missing_data[street_number] missing_data[plz] missing_data[city_name]
    ]
    expect(page).to have_css(".dt-poll-gate--fields.-even input", count: 2)
    expect(page).to have_css(".dt-poll-gate--fields.-street input", count: 2)
    expect(page).to have_css(".dt-poll-gate--fields.-town input", count: 2)
    expect(page).to have_css("input#account-data-gate-first-name[autocomplete='given-name'][autofocus]")
    expect(page).to have_css("input#account-data-gate-birth.js-poll-gate-date[aria-describedby='account-data-gate-birth-format']")
    expect(page).to have_button(I18n.t("#{gate}.data.save"))
    expect(page).to have_button(I18n.t("#{gate}.cancel"))
  end

  it "asks for a part only: no field is required" do
    render_with(%i[first_name plz])

    expect(page).not_to have_css("input[required]")
    expect(page.all("form input[type='text']").map { |input| input[:name] }).to eq %w[missing_data[first_name] missing_data[plz]]
    expect(page).not_to have_css(".dt-poll-gate--fields.-even, .dt-poll-gate--fields.-town, .dt-poll-gate--fields.-two")
  end

  it "points to the form where the address is chosen from the register" do
    render_with(%i[first_name last_name], address_path: "/account/edit_details")

    expect(page).to have_css(".dt-poll-gate--note.-after", text: I18n.t("#{keys}.window.address"))
    expect(page).to have_link(I18n.t("#{keys}.window.address_link"), href: "/account/edit_details")
  end

  it "is not there without a field to ask for" do
    render_with([])

    expect(page).not_to have_css("dialog")
  end
end
