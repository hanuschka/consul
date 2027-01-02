require "rails_helper"

describe "AI pictures of proposals and budget investments", type: :request do
  let(:author) { create(:user) }
  let(:other_user) { create(:user) }
  let(:picture) { file_fixture("clippy.jpg").binread }
  let(:ai) { instance_double(DtApi::Resources::Ai) }

  let(:proposal_draft) { create(:proposal, author: author).tap { |record| turn_into_draft(record) } }
  let(:published_proposal) { create(:proposal, author: author) }
  let(:budget) { create(:budget, :with_heading, :accepting_now) }
  let(:published_investment) do
    create(:budget_investment, budget: budget, heading: budget.heading, author: author)
  end
  let(:investment_draft) do
    create(:budget_investment, budget: budget, heading: budget.heading, author: author)
      .tap { |record| turn_into_draft(record) }
  end

  before do
    body = { "image" => Base64.strict_encode64(picture) }
    answer = instance_double(HTTParty::Response, success?: true, code: 200, parsed_response: body)
    allow(ai).to receive(:generate_image).and_return(answer)
    allow(DtApi::Client).to receive(:new).and_return(instance_double(DtApi::Client, ai: ai))
    allow(Images::MarkAiGeneratedService).to receive(:call)
      .and_return(ServiceResult.success(image_data: picture, marked: true))
  end

  def turn_into_draft(record)
    record.update_columns(draft: true, published_at: nil)
  end

  def attach_photo(record)
    ResourceImages::AttachService.from_bytes(resource: record, user: author, bytes: picture,
                                             content_type: "image/jpeg")
  end

  def reference(record)
    { resource_type: record.class.name, resource_id: record.id }
  end

  def generate_for(record)
    post ai_generate_image_and_assign_to_resource_path, params: { prompt: "A fountain", **reference(record) }
  end

  def stored(record)
    record.class.unscoped.find(record.id)
  end

  shared_examples "a refused picture" do
    it "keeps the picture and does not call the AI" do
      attach_photo(resource)
      blob_id = stored(resource).image.attachment.blob.id
      login_as(user)

      generate_for(resource)

      expect(response).to have_http_status(:not_found)
      expect(ai).not_to have_received(:generate_image)
      expect(stored(resource).image.attachment.blob.id).to eq blob_id
      expect(stored(resource).image.ai_generated).to be false
      expect(stored(resource).generated_image).to be false

      delete ai_remove_image_from_resource_path, params: reference(resource)

      expect(response).to have_http_status(:not_found)
      expect(stored(resource).image).to be_present
    end
  end

  shared_examples "a draft with AI pictures" do
    it "gets a generated picture and loses it again" do
      login_as(author)

      generate_for(resource)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body["image_url"]).to be_present
      expect(stored(resource).image.ai_generated).to be true
      expect(stored(resource).generated_image).to be true

      delete ai_remove_image_from_resource_path, params: reference(resource)

      expect(response).to have_http_status(:ok)
      expect(stored(resource).image).to be_nil
    end
  end

  context "for the author's own proposal draft" do
    let(:resource) { proposal_draft }

    it_behaves_like "a draft with AI pictures"
  end

  context "for the author's own investment draft" do
    let(:resource) { investment_draft }

    it_behaves_like "a draft with AI pictures"
  end

  context "for somebody else's published proposal" do
    let(:resource) { published_proposal }
    let(:user) { other_user }

    it_behaves_like "a refused picture"
  end

  context "for somebody else's published investment" do
    let(:resource) { published_investment }
    let(:user) { other_user }

    it_behaves_like "a refused picture"
  end

  context "for somebody else's proposal draft" do
    let(:resource) { proposal_draft }
    let(:user) { other_user }

    it_behaves_like "a refused picture"
  end

  context "for somebody else's investment draft" do
    let(:resource) { investment_draft }
    let(:user) { other_user }

    it_behaves_like "a refused picture"
  end

  context "for the author's own published proposal" do
    let(:resource) { published_proposal }
    let(:user) { author }

    it_behaves_like "a refused picture"
  end

  it "does not mark somebody else's proposal when only a picture is generated" do
    login_as(other_user)

    post ai_generate_image_path, params: { prompt: "A fountain", **reference(published_proposal) }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body["image"]).to be_present
    expect(stored(published_proposal).generated_image).to be false
  end
end
