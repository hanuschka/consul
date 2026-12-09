require "rails_helper"

describe "Adm formular answers with images", type: :request do
  let(:projekt_phase) { ProjektPhase::FormularPhase.create!(projekt: create(:projekt)) }
  let(:projekt) { projekt_phase.projekt }
  let(:formular) { projekt_phase.formular }
  let!(:image_field) { formular.formular_fields.create!(name: "Foto der Stelle", kind: "image") }
  let!(:answer) { formular.formular_answers.create!(answers: {}) }
  let!(:image) do
    create(:formular_answer_image, formular_answer: answer, formular_field_key: image_field.key,
                                   title: "Fassade Nordseite")
  end
  let(:blob_path) { %r{/rails/active_storage/blobs/.+/clippy\.jpg\?disposition=inline} }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def sign_in_with(*permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    login_as(manager.user)
  end

  def page
    Capybara.string(response.body)
  end

  context "with 'manage'" do
    before { sign_in_with(:manage) }

    it "links the image in the answers list under the image title" do
      get formular_answers_adm_projekts_phase_path(projekt_phase)

      expect(response).to have_http_status(:ok)
      expect(page).to have_link("Fassade Nordseite", href: blob_path)
    end

    it "links the image under the field name when the image has no title" do
      image.update_column(:title, nil)

      get formular_answers_adm_projekts_phase_path(projekt_phase)

      expect(page).to have_link("Foto der Stelle", href: blob_path)
    end

    it "puts the full address of the image into the CSV export" do
      get formular_answers_adm_projekts_phase_path(projekt_phase, format: :csv)

      cell = CSV.parse(response.body, col_sep: ";", headers: true).first["Foto der Stelle"]
      expect(cell).to match(%r{\Ahttp://www\.example\.com#{blob_path.source}\z})
    end
  end
end
