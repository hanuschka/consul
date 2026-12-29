require "rails_helper"

describe Projekts::Copying::IdMap do
  let(:id_map) { described_class.new }
  let(:source_phase) { create(:mitmachbox_phase) }
  let(:copy_phase) { create(:mitmachbox_phase) }

  before { id_map.register(source_phase, copy_phase) }

  it "finds the copy for a source and the source for a copy, across phase subclasses" do
    expect(id_map.copy_id_for(ProjektPhase, source_phase.id)).to eq copy_phase.id
    expect(id_map.source_id_for(ProjektPhase, copy_phase.id)).to eq source_phase.id
  end

  it "returns nil for an unknown or blank copy id" do
    expect(id_map.source_id_for(ProjektPhase, 0)).to be_nil
    expect(id_map.source_id_for(ProjektPhase, nil)).to be_nil
    expect(id_map.source_id_for(Projekt, copy_phase.id)).to be_nil
  end
end
