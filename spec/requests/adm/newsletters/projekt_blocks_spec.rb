require "rails_helper"

describe "Projekt blocks for newsletters in /adm", type: :request do
  let(:projekt) do
    create(
      :projekt,
      name: "Spielplatz am Markt",
      total_duration_start: Date.new(2026, 3, 1),
      total_duration_end: Date.new(2026, 6, 30)
    )
  end

  it "renders the email block of a projekt any visitor can open" do
    login_as(create(:administrator).user)
    projekt.page.update!(subtitle: "Wir planen den Spielplatz neu.")
    create(
      :proposal_phase,
      projekt: projekt,
      active: true,
      frontend_visibility: true,
      start_date: 1.week.ago,
      end_date: 1.week.from_now,
      phase_tab_name: "Ideen sammeln"
    )

    get adm_newsletter_projekt_block_path(projekt)

    block = Capybara.string(response.body)

    expect(response).to have_http_status(:ok)
    expect(block).to have_css("h2", text: "Spielplatz am Markt")
    expect(block).to have_text "Wir planen den Spielplatz neu."
    expect(block).to have_text "01. March 2026 to 30. June 2026"
    expect(block).to have_text "Ideen sammeln"
    expect(block).to have_link "Go to the project", href: %r{\Ahttps?://[^/]+/#{projekt.page.slug}\z}
    expect(block).to have_no_css("img")
  end

  it "renders no block for a projekt visitors cannot open" do
    login_as(create(:administrator).user)
    projekt.update!(activated: false)

    expect { get adm_newsletter_projekt_block_path(projekt) }
      .to raise_error(ActiveRecord::RecordNotFound)
  end

  it "renders no block for users who cannot write newsletters" do
    login_as(create(:user))

    get adm_newsletter_projekt_block_path(projekt)

    expect(response.body).not_to include "Spielplatz am Markt"
  end
end
