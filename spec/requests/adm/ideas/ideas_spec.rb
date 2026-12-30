require "rails_helper"

describe "Adm ideas", type: :request do
  include ActiveJob::TestHelper

  let!(:idea) { create(:idea) }
  let(:manager) { create(:idea_manager).user }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def create_officer(manage_all: false)
    Idea::Officer.create!(user: create(:user), manage_all: manage_all)
  end

  def attach_image(imageable)
    image = imageable.build_image(user: imageable.author)
    image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
    image.save!(validate: false)
    image
  end

  def toggle_accepted(value)
    patch toggle_accepted_adm_ideas_idea_path(idea), params: { idea: { accepted: value }}, as: :turbo_stream
  end

  describe "show" do
    def facts
      Nokogiri::HTML(response.body).css(".adm-detail-facts__list > div").to_h do |row|
        [row.at_css("dt").text.squish, row.at_css("dd").text.squish]
      end
    end

    def label(key)
      I18n.t("adm.ideas.ideas.show.#{key}")
    end

    it "lists the details of the idea and how far it has come" do
      idea.update_columns(on_behalf_of: "Neighbourhood club", cached_votes_up: 3)
      login_as(manager)

      get adm_ideas_idea_path(idea)

      expect(response).to have_http_status(:ok)
      expect(facts).to include(
        label(:author) => idea.author.username,
        label(:on_behalf_of_label) => "Neighbourhood club",
        label(:admin_accepted_status) => label(:not_accepted),
        label(:votes) => label(:votes_of_needed) % { given: 3, needed: idea.votes_needed_for_success }
      )
    end

    it "leaves out rows and media without content" do
      login_as(manager)

      get adm_ideas_idea_path(idea)

      expect(facts.keys).not_to include(label(:category), label(:documents_label), label(:video_url),
                                        label(:address), label(:hidden_at))
      expect(response.body).not_to include("adm-detail-media-card")
    end

    it "shows the image and the category of the idea" do
      idea.update!(category: Idea::Category.create!(name: "Environment", color: "#2e7d32", icon: "leaf"))
      attach_image(idea)
      login_as(manager)

      get adm_ideas_idea_path(idea)

      expect(facts[label(:category)]).to eq("Environment")
      expect(response.body).to include("adm-detail-media-card--bounded-image")
    end
  end

  describe "update" do
    let(:update_path) { adm_ideas_idea_path(idea) }

    it "saves the changes for an idea manager and redirects to the idea" do
      login_as(manager)

      patch update_path, params: { idea: { title: "Better bike lanes", timeframe: 45 }}

      expect(idea.reload.title).to eq("Better bike lanes")
      expect(idea.timeframe).to eq(45)
      expect(response).to redirect_to(adm_ideas_idea_path(idea))
      expect(flash[:notice]).to eq(I18n.t("adm.attribute.update.success"))
    end

    it "mails the officer when an officer is assigned" do
      officer = create_officer
      login_as(manager)

      expect { patch update_path, params: { idea: { idea_officer_id: officer.id }} }
        .to have_enqueued_mail(IdeaMailer, :notify_officer).with(idea, officer)

      expect(idea.reload.officer).to eq(officer)
    end

    it "mails the new officer when the officer is replaced" do
      old_officer = create_officer
      new_officer = create_officer
      idea.update!(officer: old_officer)
      login_as(manager)

      expect { patch update_path, params: { idea: { idea_officer_id: new_officer.id }} }
        .to have_enqueued_mail(IdeaMailer, :notify_officer).with(idea, new_officer)
    end

    it "mails nobody when the officer stays the same" do
      officer = create_officer
      idea.update!(officer: officer)
      login_as(manager)

      expect { patch update_path, params: { idea: { idea_officer_id: officer.id, timeframe: 45 }} }
        .not_to have_enqueued_mail

      expect(idea.reload.timeframe).to eq(45)
    end

    it "lets an assigned officer edit the idea" do
      officer = create_officer
      idea.update!(officer: officer)
      login_as(officer.user)

      patch update_path, params: { idea: { title: "Better bike lanes" }}

      expect(idea.reload.title).to eq("Better bike lanes")
    end

    it "redirects a plain user to the home page" do
      login_as(create(:user))

      patch update_path, params: { idea: { title: "Better bike lanes" }}

      expect(response).to redirect_to(root_path)
      expect(idea.reload.title).not_to eq("Better bike lanes")
    end
  end

  describe "destroy" do
    let(:destroy_path) { adm_ideas_idea_path(idea) }

    it "soft-deletes the idea for an idea manager and answers with no content" do
      login_as(manager)

      delete destroy_path

      expect(response).to have_http_status(:no_content)
      expect(response.body).to be_blank
      expect(Idea.find_by(id: idea.id)).to be_nil
      expect(Idea.with_hidden.find(idea.id)).to be_hidden
    end

    it "refuses an assigned officer without manage_all" do
      set_setting("ideas.admins_must_assign_officer", true)
      officer = create_officer
      idea.update!(officer: officer)
      login_as(officer.user)

      delete destroy_path

      expect(response).to redirect_to(adm_ideas_root_path)
      expect(Idea.find_by(id: idea.id)).to be_present
    end

    it "lets an officer with manage_all delete" do
      login_as(create_officer(manage_all: true).user)

      delete destroy_path

      expect(response).to have_http_status(:no_content)
      expect(Idea.find_by(id: idea.id)).to be_nil
    end

    it "redirects a plain user to the home page" do
      login_as(create(:user))

      delete destroy_path

      expect(response).to redirect_to(root_path)
      expect(Idea.find_by(id: idea.id)).to be_present
    end
  end

  describe "toggle_accepted" do
    it "accepts and un-accepts the idea for an idea manager" do
      login_as(manager)

      toggle_accepted("1")

      expect(response).to have_http_status(:ok)
      expect(idea.reload.admin_accepted_at).to be_present

      toggle_accepted("0")

      expect(idea.reload.admin_accepted_at).to be_nil
    end

    # pins today's behaviour: authorizes update?, not accept? (which is for idea managers only)
    it "is allowed for an assigned officer" do
      set_setting("ideas.admins_must_assign_officer", true)
      officer = create_officer
      idea.update!(officer: officer)
      login_as(officer.user)

      toggle_accepted("1")

      expect(response).to have_http_status(:ok)
      expect(idea.reload.admin_accepted_at).to be_present
    end

    it "is refused an officer the idea is not assigned to" do
      set_setting("ideas.admins_must_assign_officer", true)
      login_as(create_officer.user)

      toggle_accepted("1")

      expect(response).to redirect_to(adm_ideas_root_path)
      expect(idea.reload.admin_accepted_at).to be_nil
    end

    it "redirects a plain user to the home page" do
      login_as(create(:user))

      toggle_accepted("1")

      expect(response).to redirect_to(root_path)
      expect(idea.reload.admin_accepted_at).to be_nil
    end
  end

  describe "toggle_image" do
    let(:toggle_image_path) { toggle_image_adm_ideas_idea_path(idea) }

    it "conceals and shows the image for an idea manager" do
      image = attach_image(idea)
      login_as(manager)

      patch toggle_image_path

      expect(response).to redirect_to(adm_ideas_idea_path(idea))
      expect(image.reload.concealed).to be true

      patch toggle_image_path

      expect(image.reload.concealed).to be false
    end

    # pins today's behaviour: authorizes update?, not toggle_image? (which is for idea managers only)
    it "is allowed for an assigned officer" do
      set_setting("ideas.admins_must_assign_officer", true)
      officer = create_officer
      idea.update!(officer: officer)
      image = attach_image(idea)
      login_as(officer.user)

      patch toggle_image_path

      expect(image.reload.concealed).to be true
    end

    # pins today's behaviour: nothing checks that the idea has an image
    it "raises for an idea without an image" do
      login_as(manager)

      expect { patch toggle_image_path }.to raise_error(NoMethodError)
    end

    it "redirects a plain user to the home page" do
      image = attach_image(idea)
      login_as(create(:user))

      patch toggle_image_path

      expect(response).to redirect_to(root_path)
      expect(image.reload.concealed).to be false
    end
  end

  describe "update_official_answer" do
    let(:answer_path) { update_official_answer_adm_ideas_idea_path(idea) }

    def save_official_answer(text)
      patch answer_path, params: { idea: { official_answer: text }}, as: :turbo_stream
    end

    it "stores the answer for an idea manager and mails it to the author" do
      login_as(manager)

      expect { save_official_answer("<p>The city will build it</p>") }
        .to have_enqueued_mail(IdeaMailer, :notify_author_about_official_answer).with(idea)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("action=\"#{answer_path}\"")
      expect(idea.reload.official_answer).to include("The city will build it")
    end

    it "redirects a plain user to the home page" do
      login_as(create(:user))

      save_official_answer("<p>The city will build it</p>")

      expect(response).to redirect_to(root_path)
      expect(idea.reload.official_answer).to be_blank
    end
  end
end
