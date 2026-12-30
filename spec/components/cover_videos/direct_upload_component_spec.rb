require "rails_helper"

describe CoverVideos::DirectUploadComponent, type: :component, controller: ApplicationController do
  def sign_in(user)
    allow(vc_test_controller).to receive(:current_user).and_return(user)
  end

  let(:user) { create(:user) }
  let(:proposal) { create(:proposal, author: user) }
  let(:cover_video) { proposal.build_cover_video(user: user) }

  let(:builder) do
    ActionView::Helpers::FormBuilder.new(
      "proposal[cover_video_attributes]", cover_video, vc_test_controller.view_context, {}
    )
  end

  def render_component
    render_inline(CoverVideos::DirectUploadComponent.new(builder, cover_videoable: proposal,
                                                                  label_id: "cover_video_label"))
  end

  before { sign_in(user) }

  it "offers the empty field in the look of the image field" do
    render_component

    expect(page).to have_css ".dt-upload.dt-upload-field .dt-upload-tile .fa-video"
    expect(page).to have_css ".dt-upload-text strong", text: I18n.t("cover_videos.form.empty_title")
    expect(page).to have_content "MP4, MOV, WebM"
    expect(page).to have_button I18n.t("cover_videos.form.button")
    expect(page).not_to have_css ".cover-video-upload.-file-set"
  end

  it "ties the buttons to the field label and the error line" do
    render_component

    describedby = page.find(".js-cover-video-upload--select")["aria-describedby"]

    expect(describedby).to include "cover_video_label"
    expect(describedby).to include page.find(".js-cover-video-upload--errors")[:id]
    expect(page).to have_css "[role=status].js-cover-video-upload--status", visible: :all
  end

  it "hands the texts for the upload states to the script" do
    render_component

    component = page.find(".js-cover-video-upload")

    expect(component["data-uploading-text"]).to eq I18n.t("cover_videos.form.uploading", percent: "%{percent}")
    expect(component["data-uploaded-text"]).to eq I18n.t("cover_videos.form.uploaded", name: "%{name}")
    expect(component["data-drop-text"]).to eq I18n.t("custom.user_resources.sheet.drop_here")
  end
end
