require "rails_helper"

describe "AI-generated image marker in /adm", type: :request do
  let(:admin) { create(:administrator).user }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def attach_image(imageable, ai_generated: false)
    image = imageable.build_image(user: admin, ai_generated: ai_generated)
    image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
    image.save!(validate: false)
    image
  end

  describe "poll image" do
    let(:poll) { create(:poll) }

    def update_ai_generated(image, value)
      patch adm_attribute_path(record_type: "image", id: image.id),
            params: {
              attribute: "ai_generated",
              kind: "boolean",
              field_token: Adm::AttributeEditorToken.generate(image, "ai_generated", "boolean"),
              image: { ai_generated: value }
            },
            as: :turbo_stream
    end

    it "lets a projekt manager who manages the projekt switch it on and off" do
      image = attach_image(poll)
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, :manage, projekt: poll.projekt, projekt_manager: manager)
      login_as(manager.user)

      update_ai_generated(image, "true")
      expect(image.reload.ai_generated).to be true

      update_ai_generated(image, "false")
      expect(image.reload.ai_generated).to be false
    end

    it "shows the switch on for an image marked earlier" do
      image = attach_image(poll, ai_generated: true)
      login_as(admin)

      get naming_adm_projekts_phase_path(poll.projekt_phase)

      switch_form = Nokogiri::HTML(response.body).at_css("##{ActionView::RecordIdentifier.dom_id(image, :ai_generated)}")
      expect(switch_form.at_css("button[role='switch']")["aria-checked"]).to eq "true"
    end

    it "resets the marker and re-renders the editors when the image is replaced" do
      image = attach_image(poll, ai_generated: true)
      login_as(admin)

      patch adm_attribute_path(record_type: "image", id: image.id),
            params: {
              attribute: "attachment",
              kind: "image",
              field_token: Adm::AttributeEditorToken.generate(image, "attachment", "image"),
              image: { attachment: fixture_file_upload("clippy.png", "image/png") }
            },
            as: :turbo_stream

      expect(image.reload.ai_generated).to be false
      expect(response.body).to include(%(target="details_editor_image_#{image.id}"))
      expect(response.body).to include(I18n.t("adm.attribute_editor.image.poll.attachment_label"))
    end
  end

  describe "budget investment edit form" do
    let(:investment) { create(:budget_investment) }

    def update_investment(image_attributes)
      patch adm_projekts_phase_budget_investment_path(investment.budget.projekt_phase, investment),
            params: { budget_investment: { image_attributes: image_attributes } },
            headers: { "Accept" => "text/vnd.turbo-stream.html" }
    end

    it "saves the marker with the investment's image" do
      image = attach_image(investment)
      login_as(admin)

      update_investment(id: image.id, ai_generated: "1")

      expect(image.reload.ai_generated).to be true
    end

    it "creates no image for an investment without one" do
      login_as(admin)

      update_investment(attachment: "", cached_attachment: "", ai_generated: "0")

      expect(investment.reload.image).to be_nil
    end
  end
end
