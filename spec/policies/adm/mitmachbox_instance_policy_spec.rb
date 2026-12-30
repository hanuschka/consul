require "rails_helper"

describe Adm::MitmachboxInstancePolicy do
  def policy(user)
    described_class.new(user, :mitmachbox_instance)
  end

  it "allows an administrator to see and change the page" do
    admin = create(:administrator).user

    expect(policy(admin).show?).to be true
    expect(policy(admin).update?).to be true
  end

  {
    "a projekt manager" => -> { FactoryBot.create(:projekt_manager).user },
    "a moderator" => -> { FactoryBot.create(:moderator).user },
    "a plain user" => -> { FactoryBot.create(:user) }
  }.each do |description, build_user|
    it "denies #{description}" do
      user = build_user.call

      expect(policy(user).show?).to be false
      expect(policy(user).update?).to be false
    end
  end

  it "denies a visitor" do
    expect(policy(nil).show?).to be_falsey
    expect(policy(nil).update?).to be_falsey
  end
end
