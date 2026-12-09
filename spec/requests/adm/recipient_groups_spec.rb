require "rails_helper"

describe "Recipient groups in /adm", type: :request do
  let(:group) { create(:recipient_group, name: "Presse") }

  context "administrator" do
    before { login_as(create(:administrator).user) }

    it "creates a group with a default name and opens it for editing" do
      post adm_recipient_groups_path

      created = RecipientGroup.last
      expect(created.name).to eq I18n.t("adm.recipient_groups.create.default_name")
      expect(response).to redirect_to(edit_adm_recipient_group_path(created))
    end

    it "renames a group" do
      patch adm_recipient_group_path(group), params: { recipient_group: { name: "Vereine" } }

      expect(group.reload.name).to eq "Vereine"
      expect(response).to redirect_to(adm_recipient_groups_path)
    end

    it "deletes a group that no newsletter uses" do
      delete adm_recipient_group_path(group)

      expect(RecipientGroup.exists?(group.id)).to be false
      expect(response).to redirect_to(adm_recipient_groups_path)
    end

    it "keeps a group that a newsletter uses" do
      create(:newsletter, recipient_group: group)

      delete adm_recipient_group_path(group)

      expect(RecipientGroup.exists?(group.id)).to be true
      expect(response).to redirect_to(adm_recipient_groups_path)
      expect(flash[:alert]).to eq I18n.t("adm.recipient_groups.destroy.restricted")
    end

    context "with the group of a projekt's subscribers" do
      let(:group) { RecipientGroups::EnsureProjektSubscribersGroup.call(create(:projekt)) }

      it "does not rename it" do
        name = group.name

        patch adm_recipient_group_path(group), params: { recipient_group: { name: "Vereine" } }

        expect(group.reload.name).to eq name
        expect(response).to redirect_to(root_path)
      end

      it "does not delete it" do
        delete adm_recipient_group_path(group)

        expect(RecipientGroup.exists?(group.id)).to be true
        expect(response).to redirect_to(root_path)
      end
    end
  end

  it "is refused to a projekt manager who manages all projekts" do
    login_as(create(:projekt_manager, :manage_all).user)

    post adm_recipient_groups_path

    expect(RecipientGroup.count).to eq 0
    expect(response).to redirect_to(root_path)
  end

  it "is refused to a citizen" do
    login_as(create(:user))

    post adm_recipient_groups_path

    expect(RecipientGroup.count).to eq 0
    expect(response).to redirect_to(root_path)
  end
end
