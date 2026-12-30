require "rails_helper"

describe "Content blocks of a newsletter in /adm", type: :request do
  let(:draft) { create(:newsletter) }
  let(:sent) { create(:newsletter, body: "<p>Gesendet</p>", sent_at: Time.current) }

  context "administrator" do
    before { login_as(create(:administrator).user) }

    it "adds a block to a draft" do
      post adm_newsletter_content_blocks_path(draft), params: { html: "<p>Neuer Block</p>" }

      expect(response).to have_http_status(:ok)
      expect(draft.content_blocks.count).to eq 1
      expect(draft.content_blocks.first.body).to include "Neuer Block"
      expect(response.parsed_body["content_block"]["id"]).to eq draft.content_blocks.first.id
    end

    it "changes a block of a draft" do
      block = create(:site_customization_content_block, newsletter: draft, body: "<p>Alt</p>")

      patch adm_newsletter_content_block_path(draft, block), params: { html: "<p>Neu</p>" }

      expect(response).to have_http_status(:ok)
      expect(block.reload.body).to include "Neu"
    end

    it "keeps the styles of a block copied in the studio and reports nothing" do
      block = create(:site_customization_content_block, newsletter: draft, body: "<p>Alt</p>")

      patch adm_newsletter_content_block_path(draft, block), params: { html: copied_content_block_html }

      expect(response.parsed_body["stripped"]).to be false
      copied_content_block_styles.each do |declaration|
        expect(block.reload.body).to include(declaration)
      end
    end

    it "removes a block from a draft" do
      block = create(:site_customization_content_block, newsletter: draft)

      delete adm_newsletter_content_block_path(draft, block)

      expect(response).to have_http_status(:ok)
      expect(draft.content_blocks.count).to eq 0
    end

    it "adds no block to a newsletter that was sent" do
      post adm_newsletter_content_blocks_path(sent), params: { html: "<p>Nachtrag</p>" }

      expect(sent.content_blocks.count).to eq 0
      expect(response).to redirect_to(root_path)
    end

    it "neither changes nor removes a block of a newsletter that was sent" do
      block = create(:site_customization_content_block, newsletter: sent, body: "<p>Alt</p>")

      patch adm_newsletter_content_block_path(sent, block), params: { html: "<p>Neu</p>" }

      expect(block.reload.body).to include "Alt"
      expect(response).to redirect_to(root_path)

      delete adm_newsletter_content_block_path(sent, block)

      expect(sent.content_blocks.count).to eq 1
      expect(response).to redirect_to(root_path)
    end
  end

  it "is refused to a projekt manager who manages all projekts" do
    login_as(create(:projekt_manager, :manage_all).user)

    post adm_newsletter_content_blocks_path(draft), params: { html: "<p>Neuer Block</p>" }

    expect(draft.content_blocks.count).to eq 0
    expect(response).to redirect_to(root_path)
  end

  it "is refused to a citizen" do
    login_as(create(:user))

    post adm_newsletter_content_blocks_path(draft), params: { html: "<p>Neuer Block</p>" }

    expect(draft.content_blocks.count).to eq 0
    expect(response).to redirect_to(root_path)
  end
end
