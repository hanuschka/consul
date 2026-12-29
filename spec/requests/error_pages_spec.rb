require "rails_helper"

describe "Error pages", :show_exceptions, type: :request do
  let(:page) { Capybara.string(response.body) }
  let(:html) { { "Accept" => "text/html,application/xhtml+xml" } }

  def expect_error_page(title, status:)
    expect(page).to have_css("main.error-page", count: 1)
    expect(page).to have_css("main.error-page h1", text: title)
    expect(page).to have_css("h1", count: 1)
    expect(page).to have_title(/#{Regexp.escape(title)}/)
    expect(page).to have_css(".error-page--drawing svg[aria-hidden='true']")
    expect(page).to have_css(".error-page--code", text: "Error #{status}")
    expect(page).to have_css("header")
    expect(page).to have_css("footer")
  end

  def actions
    page.all(".error-page--actions a").map { |link| [link.text, link[:href]] }
  end

  it "shows a missing page inside the platform, with the way home" do
    get "/proposals/0", headers: html

    expect(response).to have_http_status(:not_found)
    expect_error_page("We could not find this page", status: 404)
    expect(actions).to eq [["Go to the home page", "/"]]
  end

  it "shows an address without a page in the same way" do
    get "/eine-seite-die-es-nicht-gibt", headers: html

    expect(response).to have_http_status(:not_found)
    expect_error_page("We could not find this page", status: 404)
  end

  it "offers the page one came from, but not the home page twice" do
    get "/proposals/0", headers: html.merge("Referer" => "http://www.example.com/proposals?page=2")

    expect(actions).to eq [["Go to the home page", "/"], ["Go back one page", "/proposals?page=2"]]
  end

  it "leaves the way back out when it leads home or elsewhere" do
    get "/proposals/0", headers: html.merge("Referer" => "http://www.example.com/")

    expect(actions).to eq [["Go to the home page", "/"]]
  end

  it "leaves the way back out when it leads to another site" do
    get "/proposals/0", headers: html.merge("Referer" => "https://elsewhere.example.org/proposals")

    expect(actions).to eq [["Go to the home page", "/"]]
  end

  it "shows an error of the platform with the way to load the page again" do
    allow_any_instance_of(ProposalsController).to receive(:index).and_raise("broken")

    get "/proposals?order=recent", headers: html

    expect(response).to have_http_status(:internal_server_error)
    expect_error_page("Something went wrong on our side", status: 500)
    expect(actions).to eq [["Reload the page", "/proposals?order=recent"], ["Go to the home page", "/"]]
  end

  it "shows a switched-off module as not available, with the way to sign in for guests" do
    Setting["process.projekts"] = nil

    get "/projekts", headers: html

    expect(response).to have_http_status(:forbidden)
    expect_error_page("This is as far as you can go here", status: 403)
    expect(page).to have_css(".error-page--text", text: "not intended for your account. If you are not signed in yet")
    expect(actions).to eq [["Sign in", new_user_session_path], ["Go to the home page", "/"]]
  end

  it "does not ask someone signed in to sign in" do
    Setting["process.projekts"] = nil
    sign_in(create(:user))

    get "/projekts", headers: html

    expect(page).to have_css(".error-page--text", text: "not intended for your account.")
    expect(page).not_to have_content("If you are not signed in yet")
    expect(actions).to eq [["Go to the home page", "/"]]
  end

  it "shows input that could not be processed" do
    allow_any_instance_of(ProposalsController).to receive(:index)
      .and_raise(ActionController::InvalidAuthenticityToken)
    sign_in(create(:user))

    get "/proposals", headers: html

    expect(response).to have_http_status(422)
    expect_error_page("Sorry, that did not work", status: 422)
  end

  it "answers in the language of the visitor" do
    get "/proposals/0", params: { locale: "de" }, headers: html

    expect(page).to have_css("h1", text: "Diese Seite haben wir nicht gefunden")
    expect(page).to have_css(".error-page--code", text: "Fehler 404")
  end

  describe "with the language switcher in the menu" do
    before do
      Setting["extended_feature.general.language_switcher_in_menu"] = "active"
      Setting["extended_feature.general.enable_google_translate"] = nil
    end

    it "shows a missing page inside the platform and offers its address in every language" do
      get "/proposals/0?order=recent", headers: html

      expect(response).to have_http_status(:not_found)
      expect_error_page("We could not find this page", status: 404)
      expect(page).to have_css("a[hreflang='de'][href='/proposals/0?locale=de&order=recent']")
      expect(page).to have_css("a[hreflang='en'][href='/proposals/0?locale=en&order=recent']")
    end

    it "keeps the languages on the platform when the address looks like another site" do
      get "http://www.example.com//elsewhere.example.org/a/b", headers: html

      expect(response).to have_http_status(:not_found)
      expect(page).to have_css("a[hreflang='en'][href='/elsewhere.example.org/a/b?locale=en']")
    end

    it "shows an error of the platform inside the platform" do
      allow_any_instance_of(ProposalsController).to receive(:index).and_raise("broken")

      get "/proposals", headers: html

      expect(response).to have_http_status(:internal_server_error)
      expect(page).to have_css("main.error-page .error-page--code", text: "Error 500")
      expect(page).to have_css("header #locale-menu-items a[href='/proposals?locale=de']")
      expect(page).to have_css("footer")
    end
  end

  it "gives a missing picture or file the status alone" do
    get "/eine-datei-die-es-nicht-gibt.png", headers: { "Accept" => "image/avif,image/webp,*/*" }

    expect(response).to have_http_status(:not_found)
    expect(response.body).to be_blank
  end

  it "answers a request for JSON in JSON" do
    get "/proposals/0", headers: { "Accept" => "application/json" }

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body).to eq("status" => 404, "error" => "Not Found")
  end

  it "has Turbolinks load the page anew instead of swapping the document" do
    get "/proposals/0", headers: html.merge("Turbolinks-Referrer" => "http://www.example.com/")

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('<meta name="turbolinks-visit-control" content="reload">')
    expect(response.body).not_to include("error-page")
  end

  it "falls back to the static page when the page of the platform fails" do
    allow_any_instance_of(ErrorPages::PageComponent).to receive(:actions).and_raise("broken too")

    get "/proposals/0", headers: html

    expect(response).to have_http_status(:not_found)
    expect(response.body).to eq Rails.public_path.join("404.html").read
  end

  it "keeps the drawings of the static pages in step with the platform" do
    { "500" => "internal", "404" => "not_found", "403" => "forbidden", "422" => "unprocessable" }.each do |file, drawing|
      static = Rails.public_path.join("#{file}.html").read
      svg = Rails.root.join("app/assets/images/custom/error_pages/#{drawing}.svg").read

      expect(static).to include(svg.strip), "public/#{file}.html has another #{drawing} drawing"
      expect(static).to include("Fehler #{file}")
    end
  end

  describe "a project that is not public" do
    let(:projekt) { create(:projekt, name: "Bürgerrat Klima") }
    let(:group_value) { create(:individual_group_value, name: "Mitglieder des Bürgerrats") }

    before { projekt.individual_group_values << group_value }

    it "names who may see it and offers a guest to sign in or register" do
      get "/#{projekt.page.slug}", headers: html

      expect(response).to have_http_status(:ok)
      expect(page).to have_css("main.error-page h1", text: "This area is not public")
      expect(page).to have_css(".error-page--text", text: "If you belong to it, please sign in.")
      expect(page).to have_css(".error-page--note", text: "Mitglieder des Bürgerrats")
      expect(page).to have_css("header")
      expect(page).not_to have_css(".error-page--code")
      expect(actions).to eq [["Sign in", new_user_session_path], ["Register", new_user_registration_path],
                             ["Go to the home page", "/"]]
    end

    it "only names the group to someone signed in who is not in it" do
      sign_in(create(:user))

      get "/#{projekt.page.slug}", headers: html

      expect(page).to have_css("main.error-page h1", text: "This area is not public")
      expect(page).not_to have_content("If you belong to it")
      expect(actions).to eq [["Go to the home page", "/"]]
    end
  end
end
