require "rails_helper"

# IdeaMailer#notify_officer: a new idea mails the default officer of its district or category,
# and /adm mails the officer an idea is assigned to.
describe "Idea officer emails", type: :request do
  include ActiveJob::TestHelper

  let(:officer) { Idea::Officer.create!(user: create(:user)) }
  let(:citizen) { create(:user) }

  before do
    set_setting("process.ideas", true)
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  describe "a citizen submits an idea" do
    before { login_as(citizen) }

    def submit(category)
      post ideas_path, params: {
        idea: {
          idea_category_id: category.id,
          resource_terms: "1",
          translations_attributes: {
            "0" => { locale: "en", title: "More benches", description: "In the park." }
          }
        }
      }
    end

    it "mails the default officer of the category and assigns the idea" do
      category = Idea::Category.create!(name: "Parks", default_idea_officer: officer)

      expect { submit(category) }
        .to have_enqueued_mail(IdeaMailer, :notify_officer)
        .with(an_object_having_attributes(author_id: citizen.id), officer)

      idea = Idea.last
      expect(idea.officer).to eq officer
      expect(response).to redirect_to(idea_path(idea))
    end

    it "mails nobody when the category has no default officer, but saves the idea" do
      category = Idea::Category.create!(name: "Parks")

      expect { submit(category) }.not_to have_enqueued_mail(IdeaMailer, :notify_officer)

      expect(Idea.last.author).to eq citizen
      expect(Idea.last.officer).to be_nil
    end
  end

  describe "an idea manager removes the officer in /adm" do
    let(:idea) { create(:idea, officer: officer) }

    # pins today's behaviour: removing the officer queues the officer mail with no officer, and the
    # mailer then sends nothing (adm/ideas/ideas_controller.rb:157)
    it "queues an officer mail that delivers nothing" do
      login_as(create(:idea_manager).user)
      ActionMailer::Base.deliveries.clear

      expect { patch adm_ideas_idea_path(idea), params: { idea: { idea_officer_id: "" }} }
        .to have_enqueued_mail(IdeaMailer, :notify_officer).with(idea, nil)

      perform_enqueued_jobs
      expect(ActionMailer::Base.deliveries).to be_empty
      expect(idea.reload.officer).to be_nil
    end
  end
end
