require "rails_helper"

# The topics of the community of a proposal: the page to edit a topic is a card like the
# page to create one, and a form that comes back with errors stays in that look. Both are
# pages of the working group (main.dt-community, spec/requests/communities_spec.rb).
describe "Topics of a community", type: :request do
  let(:author) { create(:user, :verified) }
  let(:proposal) { create(:proposal) }
  let(:community) { proposal.community }
  let(:topic) do
    Topic.create!(community: community, author: author, title: "Sonnensegel", description: "Wer kennt sich aus?")
  end

  before do
    Setting["feature.community"] = true
    login_as(author)
  end

  def page
    Nokogiri::HTML(response.body)
  end

  it "shows the edit page as a card with the way back to the topic" do
    get edit_community_topic_path(community, topic)

    expect(response).to have_http_status(:ok)
    expect(page.at_css("main.dt-community .main-content-card form")).to be_present
    expect(page.at_css("main.dt-community a.back")["href"]).to eq community_topic_path(community, topic)
    expect(page.at_css("#topic_title")["value"]).to eq "Sonnensegel"
  end

  it "labels the title visibly instead of by a placeholder" do
    get edit_community_topic_path(community, topic)

    expect(page.at_css("label[for=topic_title]").text.strip).to be_present
    expect(page.at_css("#topic_title")["placeholder"]).to be_nil

    get new_community_topic_path(community)

    expect(page.at_css("main.dt-community label[for=topic_title]").text.strip).to be_present
    expect(page.at_css("#topic_title")["placeholder"]).to be_nil
  end

  it "comes back to the edit card with the summary when the title is emptied" do
    patch community_topic_path(community, topic), params: { topic: { title: "", description: "Neu" }}

    expect(page.at_css("main.dt-community .main-content-card #error_explanation")).to be_present
    expect(topic.reload.title).to eq "Sonnensegel"
  end

  it "stores the change" do
    patch community_topic_path(community, topic), params: { topic: { title: "Sonnenschirm", description: "Neu" }}

    expect(response).to redirect_to(community_path(community))
    expect(topic.reload.title).to eq "Sonnenschirm"
  end

  it "comes back to the card of a new topic, not to the old page, when the title is missing" do
    post community_topics_path(community), params: { topic: { title: "", description: "Ohne Titel" }}

    expect(page.at_css("main.dt-community .main-content-card #error_explanation")).to be_present
    expect(Topic.count).to eq 0
  end

  it "keeps the old pages outside the new design" do
    allow(Setting).to receive(:new_design_enabled?).and_return(false)

    get edit_community_topic_path(community, topic)

    expect(response).to have_http_status(:ok)
    expect(page.at_css("main.topic-edit form")).to be_present
    expect(page.at_css("main.topic-edit .main-content-card")).to be_nil
  end
end
