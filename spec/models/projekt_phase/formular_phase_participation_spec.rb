require "rails_helper"
require "cancan/matchers"

describe ProjektPhase::FormularPhase, "participation" do
  let(:citizen) { create(:user) }
  let(:phase) do
    create(:formular_phase, active: true, user_status: "registered",
                            start_date: 1.day.ago, end_date: 1.day.from_now)
  end

  def project_manager_of(projekt)
    user = create(:user)
    manager = create(:projekt_manager, user: user)
    create(:projekt_manager_assignment, :manage, projekt: projekt, projekt_manager: manager)
    user
  end

  def set_cutoff_date(date)
    phase.settings.find_by!(key: "option.general.primary_formular_cutoff_date").update!(value: date.to_s)
  end

  def answer_for(reloaded_phase)
    FormularAnswer.new(formular: reloaded_phase.formular)
  end

  describe "who may submit" do
    it "lets a citizen who meets the restrictions submit while the phase is running" do
      expect(phase.permission_problem(citizen)).to be_nil
      expect(Ability.new(citizen)).to be_able_to(:create, answer_for(ProjektPhase.find(phase.id)))
    end

    it "does not let anyone without an account submit" do
      expect(phase.permission_problem(nil)).to eq(:not_logged_in)
    end

    it "does not let a citizen the restrictions exclude submit" do
      phase.update!(user_status: "verified")
      reloaded = ProjektPhase.find(phase.id)

      expect(reloaded.permission_problem(citizen)).to eq(:not_verified)
      expect(Ability.new(citizen)).not_to be_able_to(:create, answer_for(reloaded))
    end

    it "does not let a citizen submit while the phase is switched off" do
      phase.update!(active: false)

      expect(ProjektPhase.find(phase.id).permission_problem(citizen)).to eq(:phase_not_active)
    end

    it "does not let a citizen submit before the phase starts" do
      phase.update!(start_date: 1.day.from_now, end_date: 1.week.from_now)

      expect(ProjektPhase.find(phase.id).permission_problem(citizen)).to eq(:phase_not_current)
    end

    it "does not let a citizen submit once the phase has ended" do
      phase.update!(end_date: 1.day.ago)
      reloaded = ProjektPhase.find(phase.id)

      expect(reloaded.permission_problem(citizen)).to eq(:phase_expired)
      expect(Ability.new(citizen)).not_to be_able_to(:create, answer_for(reloaded))
    end

    it "always lets administrators and project managers submit, even after the end" do
      phase.update!(end_date: 1.day.ago, user_status: "verified")
      ended = ProjektPhase.find(phase.id)
      administrator = create(:administrator).user
      manager = project_manager_of(phase.projekt)

      expect(ended.permission_problem(administrator)).to be_nil
      expect(ended.permission_problem(manager)).to be_nil
      expect(Ability.new(administrator)).to be_able_to(:create, answer_for(ended))
      expect(Ability.new(manager)).to be_able_to(:create, answer_for(ended))
    end
  end

  describe "cutoff date" do
    it "has no cutoff while no date is set" do
      expect(phase.formular.past_cutoff_date?).to be false
    end

    it "stops citizens once the cutoff date has passed, even while the phase is running" do
      set_cutoff_date(1.day.ago.to_date)
      reloaded = ProjektPhase.find(phase.id)

      expect(reloaded.permission_problem(citizen)).to eq(:past_regular_formular_cutoff_date)
      expect(Ability.new(citizen)).not_to be_able_to(:create, answer_for(reloaded))
    end

    it "does not stop administrators and project managers after the cutoff date" do
      set_cutoff_date(1.day.ago.to_date)
      reloaded = ProjektPhase.find(phase.id)

      expect(reloaded.permission_problem(create(:administrator).user)).to be_nil
      expect(reloaded.permission_problem(project_manager_of(phase.projekt))).to be_nil
    end

    it "still accepts answers on the cutoff date itself" do
      set_cutoff_date(Time.zone.today)

      expect(ProjektPhase.find(phase.id).permission_problem(citizen)).to be_nil
    end
  end
end
