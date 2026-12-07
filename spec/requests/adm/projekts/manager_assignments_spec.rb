require "rails_helper"

describe "Adm projekt manager assignments", type: :request do
  let(:projekt) { create(:projekt) }
  let(:assigned_manager) { create(:projekt_manager) }
  let!(:assignment) do
    create(:projekt_manager_assignment, :review, projekt: projekt, projekt_manager: assigned_manager)
  end
  let(:actor) { create(:administrator).user }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(actor)
  end

  def update_assignment(record, permissions)
    patch adm_projekts_projekt_manager_assignment_path(projekt, record),
          params: { projekt_manager_assignment: { permissions: permissions } },
          headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  def manager_user(*permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    manager.user
  end

  it "saves the permissions and answers with the replaced assignment" do
    update_assignment(assignment, %w[moderate approve])

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq "text/vnd.turbo-stream.html"
    expect(response.body).to include ActionView::RecordIdentifier.dom_id(assignment)
    expect(assignment.reload.permissions).to match_array %w[moderate approve]
  end

  it "saves a permission string that does not exist" do
    update_assignment(assignment, %w[manage not_a_permission])

    # pins today's behaviour: the permissions array is not validated
    expect(assignment.reload.permissions).to match_array %w[manage not_a_permission]
  end

  context "as a projekt manager with manage on the projekt" do
    let(:actor) { manager_user(:manage) }

    it "may change the assignment of another manager" do
      update_assignment(assignment, %w[moderate])

      expect(assignment.reload.permissions).to eq %w[moderate]
    end

    it "may remove their own manage permission and is locked out afterwards" do
      own_assignment = actor.projekt_manager.projekt_manager_assignments.first

      update_assignment(own_assignment, %w[review])

      # pins today's behaviour: nothing keeps a manager from demoting themselves
      expect(own_assignment.reload.permissions).to eq %w[review]

      update_assignment(own_assignment, %w[manage])

      expect(response).to redirect_to root_path
      expect(own_assignment.reload.permissions).to eq %w[review]
    end
  end

  context "as a projekt manager with another permission only" do
    let(:actor) { manager_user(:moderate) }

    it "is redirected" do
      update_assignment(assignment, %w[manage])

      expect(response).to redirect_to root_path
      expect(assignment.reload.permissions).to eq %w[review]
    end
  end

  context "as a plain user" do
    let(:actor) { create(:user) }

    it "is redirected" do
      update_assignment(assignment, %w[manage])

      expect(response).to redirect_to root_path
      expect(assignment.reload.permissions).to eq %w[review]
    end
  end
end
