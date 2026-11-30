require "rails_helper"

describe "Formular answer attachment direct uploads", type: :request do
  def upload(path, content_type)
    Rack::Test::UploadedFile.new(path, content_type)
  end

  def fixture(name)
    Rails.root.join("spec/fixtures/files", name)
  end

  def post_file(file)
    post formular_answer_attachment_direct_uploads_path,
         params: { direct_upload: { formular_field_key: "foto_1", resource_relation: "image" }, attachment: file }
  end

  def json
    JSON.parse(response.body)
  end

  context "without logging in" do
    it "takes a jpg and hands back what the form needs to keep it" do
      post_file(upload(fixture("clippy.jpg"), "image/jpeg"))

      expect(response).to have_http_status(:ok)
      expect(json["filename"]).to eq "clippy.jpg"
      expect(json["cached_attachment"]).to be_present
      expect(json["attachment_url"]).to include "clippy.jpg"
    end

    it "takes a png" do
      post_file(upload(fixture("clippy.png"), "image/png"))

      expect(response).to have_http_status(:ok)
      expect(json["filename"]).to eq "clippy.png"
    end

    it "takes a pdf, which is handled as a document and not held to the image types" do
      post_file(upload(fixture("clippy.pdf"), "application/pdf"))

      expect(response).to have_http_status(:ok)
      expect(json["filename"]).to eq "clippy.pdf"
      expect(json["cached_attachment"]).to be_present
    end

    it "refuses a file type that is neither an image nor a pdf" do
      text_file = Tempfile.new(["notizen", ".txt"])
      text_file.write("Nur Text")
      text_file.flush

      post_file(upload(text_file.path, "text/plain"))

      expect(response).to have_http_status(:unprocessable_entity)
      expect(json["errors"]).to be_present
      expect(json.keys).not_to include("cached_attachment")
    end

    it "refuses an image bigger than 5 MB" do
      big_file = Tempfile.new(["gross", ".jpg"])
      big_file.binmode
      big_file.write("\xFF\xD8\xFF".b + ("0" * (5.megabytes + 1)))
      big_file.flush

      post_file(upload(big_file.path, "image/jpeg"))

      expect(response).to have_http_status(:unprocessable_entity)
      expect(json["errors"]).to be_present
    end

    it "refuses a request without a file" do
      post formular_answer_attachment_direct_uploads_path,
           params: { direct_upload: { formular_field_key: "foto_1", resource_relation: "image" } }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(json["errors"]).to be_present
    end
  end
end
