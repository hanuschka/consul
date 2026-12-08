require "rails_helper"

describe Projekts::GenerateBannerImageJob do
  let(:projekt) { create(:projekt) }
  let(:user) { create(:user) }

  before do
    allow(Projekts::GenerateBannerImageService).to receive(:call)
    allow(Sentry).to receive(:capture_exception)
  end

  it "returns without calling the service when the projekt no longer exists" do
    described_class.perform_now(0, user.id)

    expect(Projekts::GenerateBannerImageService).not_to have_received(:call)
  end

  it "delegates to the banner image service with the given options" do
    described_class.perform_now(projekt.id, user.id, "Ein Marktplatz im Sommer", false)

    expect(Projekts::GenerateBannerImageService).to have_received(:call).with(
      projekt: projekt, user: user, user_prompt: "Ein Marktplatz im Sommer", use_projekt_content: false
    )
  end

  it "defaults to no prompt and using the projekt content" do
    described_class.perform_now(projekt.id, user.id)

    expect(Projekts::GenerateBannerImageService).to have_received(:call).with(
      projekt: projekt, user: user, user_prompt: nil, use_projekt_content: true
    )
  end

  it "passes a nil user when the user no longer exists" do
    described_class.perform_now(projekt.id, 0)

    expect(Projekts::GenerateBannerImageService).to have_received(:call).with(
      projekt: projekt, user: nil, user_prompt: nil, use_projekt_content: true
    )
  end

  it "marks the banner image generation as completed" do
    described_class.perform_now(projekt.id, user.id)

    expect(projekt.reload.banner_image_generation_status).to eq "completed"
  end

  it "reports the error to Sentry, marks the generation as failed and does not re-raise" do
    error = StandardError.new("boom")
    allow(Projekts::GenerateBannerImageService).to receive(:call).and_raise(error)

    expect { described_class.perform_now(projekt.id, user.id) }.not_to raise_error

    expect(Sentry).to have_received(:capture_exception).with(error, extra: { projekt_id: projekt.id })
    expect(projekt.reload.banner_image_generation_status).to eq "failed"
  end
end
