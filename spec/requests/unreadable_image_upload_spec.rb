require "rails_helper"

describe "Uploading an image file that cannot be read", type: :request do
  before { login_as(create(:administrator).user) }

  def upload_of(content, filename: "marktplatz.jpg", type: "image/jpeg")
    Rack::Test::UploadedFile.new(StringIO.new(content), type, original_filename: filename)
  end

  def upload_paths
    { "file manager" => file_manager_images_path, "text editor" => ckeditor_pictures_path }
  end

  ["file manager", "text editor"].each do |place|
    it "is refused with a reason in the #{place}" do
      [
        upload_of(""),
        upload_of("", filename: "marktplatz.PNG", type: "image/png")
      ].each do |upload|
        expect { post upload_paths[place], params: { upload: upload } }.not_to change(AdminImage, :count)

        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.parsed_body.dig("error", "message")).to eq(I18n.t("files.upload_unreadable_image"))
      end
    end

    it "gives the reason in the language of the user in the #{place}" do
      post upload_paths[place], params: { upload: upload_of(""), locale: "de" }

      expect(response.parsed_body.dig("error", "message"))
        .to eq(I18n.t("files.upload_unreadable_image", locale: :de))
    end

    it "still stores a readable image in the #{place}" do
      upload = fixture_file_upload("clippy.jpg", "image/jpeg")

      expect { post upload_paths[place], params: { upload: upload } }.to change(AdminImage, :count).by(1)

      expect(response).to have_http_status(:ok)
    end
  end
end
