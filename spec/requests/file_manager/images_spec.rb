require "rails_helper"

describe "File manager images", type: :request do
  let(:azure_error_body) do
    "\xEF\xBB\xBF<?xml version=\"1.0\" encoding=\"utf-8\"?><Error>" \
      "<Code>AuthenticationFailed</Code>" \
      "<Message>Server failed to authenticate the request.</Message></Error>"
  end

  let!(:error_body_as_png) do
    AdminImage.new(title: "ChatGPT Image 27. Mai 2025", data_file_name: "chatgpt-image.png").tap do |image|
      image.storage_data.attach(
        io: StringIO.new(azure_error_body),
        filename: "chatgpt-image.png",
        content_type: "image/png"
      )
      image.save!(validate: false)
    end
  end

  before { login_as(create(:administrator).user) }

  it "lists the images of a page that holds one without a thumbnail" do
    photo = create(:admin_image, title: "Marktplatz am Abend")

    expect(error_body_as_png.storage_data.blob.content_type).to eq("application/xml")

    get file_manager_images_path, params: { type: "picture" }

    expect(response).to have_http_status(:ok)

    html = Nokogiri::HTML(response.body)
    photo_item = html.at_css(".file-upload-manager-dialog--item[data-id='#{photo.id}']")
    error_body_item = html.at_css(".file-upload-manager-dialog--item[data-id='#{error_body_as_png.id}']")

    expect(photo_item.at_css("img")).to be_present
    expect(photo_item["data-previewable"]).to eq("true")
    expect(error_body_item.at_css("img")).to be_nil
    expect(error_body_item["data-previewable"]).to eq("false")
  end

  it "shows the info panel of an image without a thumbnail" do
    get file_manager_image_path(error_body_as_png)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("chatgpt-image.png")
  end

  it "renames an image whose file is not an allowed image type" do
    patch file_manager_image_path(error_body_as_png), params: { image: { title: "Fehlerhafte Datei" } }

    expect(response).to have_http_status(:ok)
    expect(error_body_as_png.reload.title).to eq("Fehlerhafte Datei")
  end
end
