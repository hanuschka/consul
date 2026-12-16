require "rails_helper"

describe "The image credit in the forms of /adm", type: :request do
  let(:admin) { create(:administrator).user }
  let(:credit) { "©Stadt Musterhausen" }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(admin)
  end

  def attach_image(imageable, credits: nil)
    image = imageable.build_image(user: admin, credits: credits)
    image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
    image.save!(validate: false)
    imageable.reload
    image
  end

  def uploaded_image(**attributes)
    { user_id: admin.id, attachment: fixture_file_upload("clippy.jpg", "image/jpeg") }.merge(attributes)
  end

  def field(name)
    Nokogiri::HTML(response.body).at_css("input[type=text][name='#{name}[image_attributes][credits]']")
  end

  def label_of(input)
    Nokogiri::HTML(response.body).at_css("label[for='#{input["id"]}']").text.squish
  end

  def phase_of(factory)
    create(factory, projekt: create(:projekt))
  end

  describe "the field" do
    it "is in the form of a new and of an existing Vorhaben, with a label of its own" do
      get new_adm_municipal_plans_municipal_plan_path

      expect(field("municipal_plan")).to be_present
      expect(label_of(field("municipal_plan")))
        .to include I18n.t("components.kern.form.imageable_image_component.credits_label")

      plan = create(:municipal_plan)
      attach_image(plan, credits: credit)

      get edit_adm_municipal_plans_municipal_plan_path(plan)

      expect(field("municipal_plan")["value"]).to eq credit
    end

    it "is in the form of a deficiency report" do
      get new_adm_deficiency_reports_deficiency_report_path

      expect(field("deficiency_report")).to be_present
    end

    it "is in the form of an idea" do
      idea = create(:idea)

      get edit_adm_ideas_idea_path(idea), headers: { "Turbo-Frame" => "idea" }

      expect(field("idea")).to be_present
    end

    it "is in the form of an offer" do
      get edit_adm_offers_offer_path(create(:offer))

      expect(field("offer")).to be_present
    end

    it "is in the form of a milestone" do
      get new_adm_projekts_phase_milestone_path(phase_of(:notification_milestone_phase))

      expect(field("milestone")).to be_present
    end

    it "is in the form of an argument" do
      get new_adm_projekts_phase_projekt_argument_path(phase_of(:notification_argument_phase))

      expect(field("projekt_argument")).to be_present
    end

    it "is in the form of an event" do
      get new_adm_projekts_phase_projekt_event_path(phase_of(:notification_event_phase))

      expect(field("projekt_event")).to be_present
    end

    it "is in the form of a place of interest" do
      get new_adm_projekts_phase_projekt_point_of_interest_pin_path(create(:point_of_interest_phase))

      expect(field("projekt_point_of_interest_pin")).to be_present
    end

    it "stays away from the profile pictures" do
      get edit_adm_system_user_path

      expect(response.body).to include("[image_attributes][attachment]")
      expect(response.body).not_to include("[image_attributes][credits]")

      get new_adm_api_client_path

      expect(response.body).to include("[image_attributes][attachment]")
      expect(response.body).not_to include("[image_attributes][credits]")
    end
  end

  describe "the credit of a Vorhaben" do
    let(:released) { create(:municipal_plan, :published, version: "1.0") }

    def shown_credits(path)
      get path

      Nokogiri::HTML(response.body).css(".image-credit-label").map { |label| label["title"] }
    end

    def edit_and_release(image_attributes)
      copy = ::MunicipalPlans::WorkingCopyService.call(released)
      image_attributes = image_attributes.merge(id: copy.image.id) if copy.image

      patch adm_municipal_plans_municipal_plan_path(copy),
            params: { municipal_plan: { image_attributes: image_attributes }}
      patch release_adm_municipal_plans_municipal_plan_path(copy)
      released.reload
    end

    before do
      Setting["process.municipal_plans"] = true
      cookies["municipal_plans_view"] = "tiles"
    end

    it "shows on the card and on the page once it is released" do
      edit_and_release(uploaded_image(credits: credit))

      expect(shown_credits(municipal_plans_path)).to eq [credit]
      expect(shown_credits(municipal_plan_path(released))).to include credit
    end

    it "changes without a new image" do
      attach_image(released, credits: "©Altes Archiv")

      edit_and_release(attachment: "", cached_attachment: "", credits: credit)

      expect(released.image.attachment).to be_attached
      expect(shown_credits(municipal_plans_path)).to eq [credit]
      expect(shown_credits(municipal_plan_path(released))).to include(credit)
      expect(shown_credits(municipal_plan_path(released))).not_to include("©Altes Archiv")
    end

    it "leaves no label behind when it is cleared" do
      attach_image(released, credits: credit)

      edit_and_release(attachment: "", cached_attachment: "", credits: "")

      expect(released.image.attachment).to be_attached
      expect(shown_credits(municipal_plans_path)).to be_empty
      expect(shown_credits(municipal_plan_path(released))).to be_empty
    end

    it "is kept when something else is edited and released" do
      attach_image(released, credits: credit)
      copy = ::MunicipalPlans::WorkingCopyService.call(released)

      patch adm_municipal_plans_municipal_plan_path(copy),
            params: { municipal_plan: { short_description: "Neue Fassung",
                                        image_attributes: { id: copy.image.id, attachment: "",
                                                            credits: credit }}}
      patch release_adm_municipal_plans_municipal_plan_path(copy)

      expect(released.reload.short_description).to eq "Neue Fassung"
      expect(released.image.credits).to eq credit
    end

    it "creates no image when only a credit is typed in" do
      plan = create(:municipal_plan)

      patch adm_municipal_plans_municipal_plan_path(plan),
            params: { municipal_plan: { image_attributes: { attachment: "", cached_attachment: "",
                                                            credits: credit }}}

      expect(plan.reload.image).to be_nil
    end
  end

  describe "a deficiency report recorded in the backend" do
    let(:category) { create(:deficiency_report_category) }

    before { create(:deficiency_report_status) }

    def record_report(image_attributes)
      post adm_deficiency_reports_deficiency_reports_path, params: {
        deficiency_report: {
          title: "Broken street lamp", description: "The lamp stays dark.",
          deficiency_report_category_id: category.id,
          map_location_attributes: { latitude: 50.7956, longitude: 7.2044, zoom: 12,
                                     rendering_library: "leaflet" },
          image_attributes: image_attributes
        }
      }
    end

    it "keeps the image chosen in the form, with its credit" do
      expect { record_report(uploaded_image(credits: credit)) }.to change(DeficiencyReport, :count).by(1)

      expect(DeficiencyReport.last.image&.attachment).to be_attached
      expect(DeficiencyReport.last.image.credits).to eq credit
    end

    it "is recorded without an image when none is chosen" do
      expect { record_report(user_id: admin.id, attachment: "", cached_attachment: "", credits: "") }
        .to change(DeficiencyReport, :count).by(1)

      expect(DeficiencyReport.last.image).to be_nil
    end
  end
end
