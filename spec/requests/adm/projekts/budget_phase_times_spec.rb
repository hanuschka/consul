require "rails_helper"

describe "Adm setting the time of a budget phase", type: :request do
  let(:projekt_phase) { create(:budget_phase) }
  let(:projekt) { projekt_phase.projekt }
  let(:phases) { projekt_phase.reload.budget.phases }
  let(:prices) { phases.publishing_prices }
  let(:actor) { create(:administrator).user }
  let(:day) { Time.zone.local(2027, 3, 10) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    phases.where.not(kind: %w[valuating publishing_prices balloting]).update_all(enabled: false)
    phases.valuating.update_columns(starts_at: day - 9.days, ends_at: day)
    prices.update_columns(starts_at: day, ends_at: day + 3.days)
    phases.balloting.update_columns(starts_at: day + 3.days, ends_at: day + 9.days)
    login_as(actor)
  end

  def field(name)
    get edit_adm_projekts_phase_budget_phase_path(projekt_phase, prices)
    Nokogiri::HTML(response.body).at_css("input[name='budget_phase[#{name}]']")
  end

  # Saves the way the editor does: with the token its own form carries.
  def save(name, value)
    form = field(name).ancestors("form").first
    hidden = form.css("input[type=hidden]").to_h { |input| [input["name"], input["value"]] }
    patch form["action"], params: hidden.merge("budget_phase[#{name}]" => value),
                          headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  it "offers a date and a time for the start and the end" do
    expect(field(:starts_at)["type"]).to eq "datetime-local"
    expect(field(:starts_at)["value"]).to eq "2027-03-10T00:00"
    expect(field(:ends_at)["value"]).to eq "2027-03-13T00:00"
    expect(field(:ends_at)["aria-labelledby"]).to be_present
  end

  it "saves a price phase from 10:00 to 12:00 of one day and lets the vote begin at 12:00" do
    save(:starts_at, "2027-03-10T10:00")
    save(:ends_at, "2027-03-10T12:00")

    expect(response).to have_http_status(:ok)
    expect(prices.reload).to have_attributes(starts_at: day + 10.hours, ends_at: day + 12.hours)
    expect(phases.valuating.reload.ends_at).to eq day + 10.hours
    expect(phases.balloting.reload.starts_at).to eq day + 12.hours
  end

  it "refuses an end before the start on the same day" do
    save(:starts_at, "2027-03-10T10:00")
    save(:ends_at, "2027-03-10T09:00")

    expect(prices.reload.ends_at).to eq day + 3.days
  end

  it "lists the time only where a phase changes during the day" do
    prices.update_columns(ends_at: day + 12.hours)
    get budget_phases_adm_projekts_phase_path(projekt_phase)
    cells = Nokogiri::HTML(response.body).css("#budget_phase_#{prices.id} td").map { |cell| cell.text.squish }

    expect(cells[0]).to eq "10.03.2027"
    expect(cells[1]).to start_with "10.03.2027, 12:00"
  end

  context "as a projekt manager with manage on the projekt" do
    let(:actor) do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, :manage, projekt: projekt, projekt_manager: manager)
      manager.user
    end

    it "may set the time" do
      save(:starts_at, "2027-03-10T10:00")

      expect(prices.reload.starts_at).to eq day + 10.hours
    end
  end
end
