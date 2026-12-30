require "rails_helper"

describe "Formular answers with images", type: :request do
  include ActiveJob::TestHelper

  let(:phase) do
    create(:formular_phase, active: true, user_status: "registered",
                            start_date: 1.day.ago, end_date: 1.day.from_now)
  end
  let(:formular) { phase.formular }
  let(:submitter) { create(:user) }

  def jpg
    Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/clippy.jpg"), "image/jpeg")
  end

  def png
    Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/clippy.png"), "image/png")
  end

  describe "submitting an image field" do
    let!(:image_field) { formular.formular_fields.create!(name: "Foto", kind: "image") }

    def image_attributes(title: "Fassade Nordseite", file: jpg)
      { title: title, attachment: file, formular_field_key: image_field.key }
    end

    def submit(images, options = {})
      post formular_answers_path, **options,
           params: { formular_answer: { formular_id: formular.id, formular_answer_images_attributes: images } }
    end

    before do
      InvisibleCaptcha.timestamp_enabled = false
      login_as(submitter)
    end

    after { InvisibleCaptcha.timestamp_enabled = true }

    it "stores the image with the key of its field and its title" do
      expect { submit("0" => image_attributes) }.to change(FormularAnswerImage, :count).by(1)

      image = FormularAnswerImage.last
      expect(image.formular_answer).to eq FormularAnswer.last
      expect(image.formular_field_key).to eq image_field.key
      expect(image.title).to eq "Fassade Nordseite"
      expect(image.attachment).to be_attached
    end

    it "lets an optional image field stay empty" do
      expect { submit({}) }.to change(FormularAnswer, :count).by(1)

      expect(FormularAnswer.last.formular_answer_images).to be_empty
    end

    it "accepts two images for the same field" do
      # pins today's behaviour: no server-side limit, only the form hides its add link after the first image
      submit("0" => image_attributes(title: "Vorne"), "1" => image_attributes(title: "Hinten", file: png))

      images = FormularAnswerImage.where(formular_field_key: image_field.key)
      expect(images.pluck(:title)).to contain_exactly("Vorne", "Hinten")
    end

    it "raises on a title longer than 80 characters and stores nothing" do
      # pins today's behaviour: the title length validation is commented out, the 80 character column refuses the insert
      expect { submit("0" => image_attributes(title: "a" * 81)) }.to raise_error(ActiveRecord::ValueTooLong)

      expect(FormularAnswer.count).to eq 0
      expect(FormularAnswerImage.count).to eq 0
    end

    context "when the image field is required" do
      before { image_field.update!(required: true) }

      it "does not save an answer without an image and says the field is blank" do
        expect { submit({}) }.not_to change(FormularAnswer, :count)

        expect(flash[:alert]).to eq I18n.t("custom.formular_answer.errors.blank")
        expect(FormularAnswerImage.count).to eq 0
      end

      it "saves the answer once the image is there" do
        expect { submit("0" => image_attributes) }.to change(FormularAnswer, :count).by(1)
          .and change(FormularAnswerImage, :count).by(1)
      end
    end

    it "shows the image with its title as caption and alt text on the success page" do
      submit({ "0" => image_attributes }, xhr: true)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("<figcaption>Fassade Nordseite")
      expect(response.body).to include('alt=\"Fassade Nordseite\"')
    end
  end

  describe "answering a follow-up letter with an image field" do
    let!(:follow_up_field) do
      formular.formular_fields.create!(name: "Nachweis", kind: "image", follow_up: true)
    end
    let(:answer) { formular.formular_answers.create!(answers: {}, submitter: submitter) }
    let!(:old_image) do
      create(:formular_answer_image, formular_answer: answer, formular_field_key: follow_up_field.key,
                                     title: "Altes Foto")
    end
    let(:replacement) do
      {
        "0" => { id: old_image.id, _destroy: "1" },
        "1" => { title: "Neues Foto", attachment: png, formular_field_key: follow_up_field.key }
      }
    end

    def update_images(images)
      patch formular_answer_path(answer), xhr: true,
            params: { formular_answer: { formular_answer_images_attributes: images } }.merge(token_params)
    end

    shared_examples "a follow-up update that leaves the images alone" do
      it "does not replace the image" do
        # pins today's behaviour: update only merges the answers hash, the nested image attributes are never assigned
        update_images(replacement)

        expect(response).to have_http_status(:ok)
        expect(answer.formular_answer_images.pluck(:title)).to eq ["Altes Foto"]
      end

      it "does not delete an optional image" do
        update_images("0" => { id: old_image.id, _destroy: "1" })

        expect(response).to have_http_status(:ok)
        expect(answer.formular_answer_images.pluck(:id)).to eq [old_image.id]
      end
    end

    context "as the logged in submitter" do
      let(:token_params) { {} }

      before { login_as(submitter) }

      it_behaves_like "a follow-up update that leaves the images alone"

      it "does not delete a required image either" do
        # pins today's behaviour: a deletion request never reaches the model, so the presence check has nothing to catch
        follow_up_field.update!(required: true)

        update_images("0" => { id: old_image.id, _destroy: "1" })

        expect(response).to have_http_status(:ok)
        expect(answer.formular_answer_images.pluck(:id)).to eq [old_image.id]
      end
    end

    context "with the token of its own letter, without logging in" do
      let(:letter) { FormularFollowUpLetter.create!(formular: formular, subject: "Ihr Foto", body: "Bitte ergänzen") }
      let(:recipient) do
        FormularFollowUpLetterRecipient.create!(formular_follow_up_letter: letter, formular_answer: answer)
      end
      let(:token_params) { { token: recipient.reload.subscription_token } }

      it_behaves_like "a follow-up update that leaves the images alone"
    end
  end
end
