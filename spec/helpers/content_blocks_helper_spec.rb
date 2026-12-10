require "rails_helper"

describe ContentBlocksHelper, type: :helper do
  before do
    allow(helper).to receive(:current_user).and_return(nil)
  end

  it "renders nothing for a blank block the viewer cannot edit" do
    expect(helper.render_custom_block("home_page_1")).to eq("")
  end
end
