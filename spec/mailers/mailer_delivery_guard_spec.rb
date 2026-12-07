require "rails_helper"

describe Mailer do
  it "delivers to an ordinary address" do
    expect { Mailer.user_invite("neu@beispiel.de").deliver_now }
      .to change { ActionMailer::Base.deliveries.count }.by(1)
  end

  it "does not deliver to an @example.com address" do
    expect { Mailer.user_invite("neu@example.com").deliver_now }
      .not_to change { ActionMailer::Base.deliveries.count }
  end

  it "does not deliver to an address that merely contains @example.com" do
    expect { Mailer.user_invite("neu@example.com.au").deliver_now }
      .not_to change { ActionMailer::Base.deliveries.count }
  end

  it "does not deliver without an address" do
    expect { Mailer.user_invite(nil).deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
  end

  # pins today's behaviour: the check is case sensitive and only looks for the exact text "@example.com"
  it "delivers to an @EXAMPLE.COM address" do
    expect { Mailer.user_invite("neu@EXAMPLE.COM").deliver_now }
      .to change { ActionMailer::Base.deliveries.count }.by(1)
  end

  it "delivers to a subdomain of example.com" do
    expect { Mailer.user_invite("neu@mail.example.com").deliver_now }
      .to change { ActionMailer::Base.deliveries.count }.by(1)
  end
end
