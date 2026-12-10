require "rails_helper"

describe "Loofah CSS safelist" do
  it "allows the additional CSS properties" do
    expect(Loofah::HTML5::SafeList::ALLOWED_CSS_PROPERTIES).to include("position", "max-height", "min-height")
  end

  it "eager loads the application without errors" do
    expect { Rails.autoloaders.main.eager_load }.not_to raise_error
  end
end
