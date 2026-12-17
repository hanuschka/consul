require "rails_helper"

describe DemoInstance::Resetter do
  def use_url(url)
    Setting["url"] = url
  end

  before do
    allow(Geocoder).to receive(:search).and_return([])
    use_url("https://demo.demokratie.today")
  end

  describe "on any other instance" do
    let!(:proposal) { create(:proposal, title: "Vorschlag einer Bürgerin") }
    let!(:user) { create(:user) }

    before do
      DemoInstance.baseline_at = 1.day.ago
      use_url("https://beteiligung.example.org")
    end

    it "stops before it removes anything" do
      expect { DemoInstance::Resetter.call }.to raise_error(DemoInstance::NotDemoInstance)

      expect(Proposal.exists?(proposal.id)).to be true
      expect(User.exists?(user.id)).to be true
    end

    it "stops on a production server even when forced" do
      allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new("production"))

      expect { DemoInstance::Resetter.call(force: true) }.to raise_error(DemoInstance::NotDemoInstance)

      expect(Proposal.exists?(proposal.id)).to be true
      expect(User.exists?(user.id)).to be true
    end
  end

  it "refuses to run before the first build" do
    expect { DemoInstance::Resetter.call }.to raise_error(DemoInstance::Error, /baseline/)
  end

  context "after the first build" do
    let!(:old_proposal) { create(:proposal, title: "Vorher angelegt") }
    let(:seeded) { Proposal.where.not(id: old_proposal.id).first }

    before do
      DemoInstance::Seeder.call
      DemoInstance.baseline_at = Time.current
    end

    it "removes what visitors added and keeps the build and older content" do
      visitor = create(:user)
      admin = create(:administrator).user
      visitor_proposal = create(:proposal, author: visitor, title: "Besuchervorschlag")
      seeded.vote_by(voter: visitor, vote: "yes")
      visitor_comment = create(:comment, commentable: seeded, user: visitor)
      admin_comment = create(:comment, commentable: seeded, user: admin)
      votes_before = seeded.reload.cached_votes_up

      started = Time.current.change(usec: 0)
      DemoInstance::Resetter.call

      expect(Proposal.unscoped.exists?(visitor_proposal.id)).to be false
      expect(Comment.unscoped.exists?(visitor_comment.id)).to be false
      expect(User.unscoped.exists?(visitor.id)).to be false
      expect(Comment.exists?(admin_comment.id)).to be true
      expect(User.exists?(admin.id)).to be true
      expect(Proposal.exists?(old_proposal.id)).to be true
      expect(seeded.reload.cached_votes_up).to eq votes_before - 1
      expect(DemoInstance.baseline_at).to be >= started
    end
  end
end
