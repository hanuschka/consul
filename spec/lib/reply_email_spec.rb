require "rails_helper"

describe ReplyEmail do
  let(:proposal) { create(:proposal) }
  let(:parent_author) { create(:user) }
  let(:parent) { create(:comment, commentable: proposal, user: parent_author) }
  let(:reply) { create(:comment, commentable: proposal, parent: parent) }
  let(:reply_email) { described_class.new(reply) }

  it "is addressed to the author of the comment that was answered" do
    expect(reply_email.recipient).to eq parent_author
    expect(reply_email.to).to eq parent_author.email
  end

  it "uses the reply subject of the mailers" do
    expect(reply_email.subject).to eq I18n.t("mailers.reply.subject")
  end

  it "exposes the commented resource of the reply" do
    expect(reply_email.commentable).to eq proposal
  end

  it "can be sent when the resource and the recipient exist" do
    expect(reply_email).to be_can_be_sent
  end

  it "can not be sent when the commented resource is gone" do
    allow(reply).to receive(:commentable).and_return(nil)

    expect(reply_email).not_to be_can_be_sent
  end

  it "can not be sent when the comment that was answered has no author" do
    allow(reply).to receive(:parent).and_return(instance_double(Comment, author: nil))

    expect(reply_email).not_to be_can_be_sent
  end
end
