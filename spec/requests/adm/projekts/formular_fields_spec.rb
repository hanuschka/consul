require "rails_helper"

describe "Adm formular fields", type: :request do
  let(:phase) { create(:formular_phase) }
  let(:projekt) { phase.projekt }
  let(:formular) { phase.formular }
  let(:actor) { create(:administrator).user }
  let(:formular_path) { formular_adm_projekts_phase_path(phase) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(actor)
  end

  def create_field(**attributes)
    post adm_projekts_phase_formular_fields_path(phase), params: { formular_field: attributes }
  end

  def update_field(field, **attributes)
    patch adm_projekts_phase_formular_field_path(phase, field), params: { formular_field: attributes }
  end

  def add_field(name, given_order)
    formular.formular_fields.create!(name: name, kind: "string", given_order: given_order)
  end

  def manager_user(*permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    manager.user
  end

  describe "creating a field" do
    it "adds the field with a key made of its name and id" do
      expect { create_field(name: "Your name", kind: "string", required: "1") }
        .to change { formular.formular_fields.count }.by(1)

      field = formular.formular_fields.last
      expect(response).to redirect_to formular_path
      expect(flash[:notice]).to eq I18n.t("adm.projekts.formular_fields.create.success")
      expect(field).to have_attributes(name: "Your name", kind: "string", required: true)
      expect(field.key).to eq "your_name_#{field.id}"
    end

    it "puts the field after the existing ones" do
      add_field("First", 1)
      add_field("Second", 2)

      create_field(name: "Third", kind: "textarea")

      expect(formular.formular_fields.find_by!(kind: "textarea").given_order).to eq 3
    end

    it "shows the form again with status 422 without a name" do
      expect { create_field(name: "", kind: "string") }.not_to change(FormularField, :count)

      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  describe "updating a field" do
    let!(:field) { add_field("Your name", 1) }

    it "saves the changes and keeps the key" do
      key = field.key

      update_field(field, name: "Full name", required: "1")

      expect(response).to redirect_to formular_path
      expect(flash[:notice]).to eq I18n.t("adm.projekts.formular_fields.update.success")
      expect(field.reload).to have_attributes(name: "Full name", required: true, key: key)
    end

    it "shows the form again with status 422 without a name" do
      update_field(field, name: "")

      expect(response).to have_http_status(:unprocessable_entity)
      expect(field.reload.name).to eq "Your name"
    end
  end

  describe "deleting a field" do
    let!(:first) { add_field("First", 1) }
    let!(:second) { add_field("Second", 2) }
    let!(:third) { add_field("Third", 3) }

    it "removes the field and leaves the order of the others as it was" do
      expect { delete adm_projekts_phase_formular_field_path(phase, second) }
        .to change { formular.formular_fields.count }.by(-1)

      expect(response).to redirect_to formular_path
      expect(flash[:notice]).to eq I18n.t("adm.projekts.formular_fields.destroy.success")
      # pins today's behaviour: the remaining fields are not renumbered
      expect(formular.formular_fields.reload.map(&:given_order)).to eq [1, 3]
    end
  end

  describe "reordering the fields" do
    let!(:first) { add_field("First", 1) }
    let!(:second) { add_field("Second", 2) }
    let!(:third) { add_field("Third", 3) }

    it "stores the position of each id in the tree" do
      tree = [third, first, second].map { |field| { id: field.id.to_s } }

      patch reorder_adm_projekts_phase_formular_fields_path(phase), params: { tree: tree }, as: :json

      expect(response).to have_http_status(:ok)
      expect(formular.formular_fields.reload).to eq [third, first, second]
      expect(third.reload.given_order).to eq 1
    end

    it "crashes without a tree" do
      # pins today's behaviour: params[:tree] is not checked and nil.map raises
      expect {
        patch reorder_adm_projekts_phase_formular_fields_path(phase), params: {}, as: :json
      }.to raise_error(NoMethodError)
    end
  end

  describe "access" do
    let!(:field) { add_field("Your name", 1) }

    context "as a projekt manager with manage on the projekt" do
      let(:actor) { manager_user(:manage) }

      it "may delete a field" do
        expect { delete adm_projekts_phase_formular_field_path(phase, field) }.to change(FormularField, :count).by(-1)
      end
    end

    context "as a projekt manager with another permission only" do
      let(:actor) { manager_user(:moderate) }

      it "is redirected" do
        expect { delete adm_projekts_phase_formular_field_path(phase, field) }.not_to change(FormularField, :count)

        expect(response).to redirect_to root_path
      end
    end

    context "as a plain user" do
      let(:actor) { create(:user) }

      it "is redirected" do
        expect { create_field(name: "Other", kind: "string") }.not_to change(FormularField, :count)

        expect(response).to redirect_to root_path
      end
    end
  end
end
