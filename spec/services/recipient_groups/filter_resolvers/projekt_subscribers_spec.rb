require "rails_helper"

describe RecipientGroups::FilterResolvers::ProjektSubscribers do
  let(:projekt) { create(:projekt) }

  def subscribe(user, to: projekt, active: true)
    ProjektSubscription.create!(projekt: to, user: user, active: active)
  end

  it "returns the active subscribers of the projekt" do
    subscribe(create(:user, email: "sub@x.test"))

    expect(described_class.new("projekt_id" => projekt.id.to_s).emails).to eq ["sub@x.test"]
  end

  it "leaves out ended subscriptions, other projekts and erased accounts" do
    subscribe(create(:user, email: "sub@x.test"))
    subscribe(create(:user, email: "ended@x.test"), active: false)
    subscribe(create(:user, email: "other@x.test"), to: create(:projekt))
    subscribe(create(:user, email: "erased@x.test", erased_at: Time.current))

    expect(described_class.new("projekt_id" => projekt.id.to_s).emails).to eq ["sub@x.test"]
  end

  it "returns nothing when no projekt is given" do
    subscribe(create(:user))

    expect(described_class.new({}).emails).to eq []
  end
end
