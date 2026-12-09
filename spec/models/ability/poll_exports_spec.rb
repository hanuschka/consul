require "rails_helper"
require "cancan/matchers"

describe Ability, "poll exports" do
  let(:phase) { create(:voting_phase) }
  let(:poll) { phase.poll }
  let(:question) { create(:poll_question, poll: poll) }

  def projekt_manager_of(projekt, permission)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, projekt: projekt, projekt_manager: manager, permissions: [permission])
    manager.user
  end

  shared_examples "may download the poll exports" do
    it "may download the results of the poll" do
      expect(Ability.new(user)).to be_able_to(:csv_answers_votes, poll)
    end

    it "may download the results of a question, also by street" do
      expect(Ability.new(user)).to be_able_to(:csv_answers_votes, question)
      expect(Ability.new(user)).to be_able_to(:csv_answers_streets, question)
    end
  end

  shared_examples "may not download the poll exports" do
    it "may not download the results of the poll" do
      expect(Ability.new(user)).not_to be_able_to(:csv_answers_votes, poll)
    end

    it "may not download the results of a question, neither in total nor by street" do
      expect(Ability.new(user)).not_to be_able_to(:csv_answers_votes, question)
      expect(Ability.new(user)).not_to be_able_to(:csv_answers_streets, question)
    end
  end

  context "administrator" do
    let(:user) { create(:administrator).user }

    it_behaves_like "may download the poll exports"
  end

  context "projekt manager who manages the projekt" do
    let(:user) { projekt_manager_of(phase.projekt, "manage") }

    it_behaves_like "may download the poll exports"
  end

  context "projekt manager who may only moderate the projekt" do
    let(:user) { projekt_manager_of(phase.projekt, "moderate") }

    it_behaves_like "may not download the poll exports"
  end

  context "projekt manager of another projekt" do
    let(:user) { projekt_manager_of(create(:projekt), "manage") }

    it_behaves_like "may not download the poll exports"
  end

  context "citizen" do
    let(:user) { create(:user) }

    it_behaves_like "may not download the poll exports"
  end
end
