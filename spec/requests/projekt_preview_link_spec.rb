require "rails_helper"

describe "Preview link of a hidden projekt", type: :request do
  let(:projekt) { create(:projekt) }
  let(:phase) do
    create(:point_of_interest_phase, projekt: projekt, active: true,
                                     start_date: 1.day.ago, end_date: 1.day.from_now)
  end
  let(:pin) do
    phase.projekt_point_of_interest_pins.create!(
      author: create(:user), title: "Rats-Apotheke",
      map_location_attributes: { latitude: 50.928, longitude: 11.589, zoom: 15 }
    )
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)

    projekt.generate_preview_code_if_nedded!
    projekt.update!(activated: false)
  end

  def open_preview(projekt, code = projekt.preview_code)
    get page_path(projekt.page.slug, preview_code: code)
  end

  def popup_data(pin, **params)
    get json_data_projekt_point_of_interest_pin_path(pin, **params), as: :json
  end

  def load_tab(phase)
    get projekt_phase_footer_tab_page_path(phase.projekt.page, phase, format: :js), xhr: true
  end

  describe "popup of a point of interest" do
    it "is served to a guest who opened the preview link" do
      open_preview(projekt)
      expect(response).to have_http_status(:ok)

      popup_data(pin)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body["title"]).to eq "Rats-Apotheke"
    end

    it "is served when the request itself carries the preview code" do
      popup_data(pin, preview_code: projekt.preview_code)

      expect(response).to have_http_status(:ok)
    end

    it "stays hidden without the preview link" do
      popup_data(pin)

      expect(response).to have_http_status(:not_found)
    end

    it "stays hidden with a wrong preview code" do
      open_preview(projekt, "wrong")
      popup_data(pin)
      expect(response).to have_http_status(:not_found)

      popup_data(pin, preview_code: "wrong")
      expect(response).to have_http_status(:not_found)
    end

    it "is not unlocked by the preview link of another projekt" do
      other_projekt = create(:projekt)
      other_projekt.generate_preview_code_if_nedded!

      open_preview(other_projekt)
      popup_data(pin)
      expect(response).to have_http_status(:not_found)

      popup_data(pin, preview_code: other_projekt.preview_code)
      expect(response).to have_http_status(:not_found)
    end

    it "stays hidden once the preview code has been renewed" do
      open_preview(projekt)
      projekt.regenerate_preview_code

      popup_data(pin)

      expect(response).to have_http_status(:not_found)
    end

    it "stays hidden for a phase the public cannot see, preview or not" do
      phase.update!(active: false)
      open_preview(projekt)

      popup_data(pin)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "phase tab loaded after the page" do
    it "is served to a guest who opened the preview link" do
      open_preview(projekt)

      load_tab(phase)

      expect(response).to have_http_status(:ok)
    end

    it "stays hidden without the preview link" do
      load_tab(phase)

      expect(response).to have_http_status(:not_found)
    end
  end
end
