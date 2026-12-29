require "rails_helper"

describe Mitmachbox::WifiForm do
  around { |example| I18n.with_locale(:de) { example.run } }

  describe "casting" do
    it "trims the SSID but leaves the password as typed" do
      form = described_class.new(ssid: "  Rathaus-Gast \n", password: " geheim 123 ")

      expect(form.ssid).to eq "Rathaus-Gast"
      expect(form.password).to eq " geheim 123 "
    end

    it "reads the checkbox strings" do
      expect(described_class.new(open: "1").open?).to be true
      expect(described_class.new(open: "0").open?).to be false
      expect(described_class.new.open?).to be false
    end
  end

  describe "validation on create" do
    it "is valid with an SSID and a password" do
      expect(described_class.new(ssid: "Gast", password: "geheim123").valid?(:create)).to be true
    end

    it "is valid with an SSID and the open flag, without a password" do
      expect(described_class.new(ssid: "Gast", open: "1").valid?(:create)).to be true
    end

    it "asks for the network name" do
      form = described_class.new(ssid: "   ", password: "geheim123")

      expect(form.valid?(:create)).to be false
      expect(form.errors[:ssid]).to eq ["Bitte geben Sie den Namen des Netzes ein."]
    end

    it "asks for a password or the open flag" do
      form = described_class.new(ssid: "Gast", password: "")

      expect(form.valid?(:create)).to be false
      expect(form.errors[:password]).to eq ["Bitte geben Sie ein Passwort ein oder wählen Sie „Offenes Netz (ohne Passwort)“."]
    end

    it "reports both texts for an empty form" do
      form = described_class.new

      expect(form.valid?(:create)).to be false
      expect(form.errors.attribute_names).to contain_exactly(:ssid, :password)
    end

    it "leaves the length of the password to the platform" do
      expect(described_class.new(ssid: "Gast", password: "kurz").valid?(:create)).to be true
    end
  end

  describe "validation on update" do
    it "needs no SSID, only the password or the open flag" do
      expect(described_class.new(password: "geheim123").valid?(:update)).to be true
      expect(described_class.new(open: "1").valid?(:update)).to be true
      expect(described_class.new.valid?(:update)).to be false
    end
  end

  describe "#password_for_api" do
    it "is the password for a protected network" do
      expect(described_class.new(password: "geheim123").password_for_api).to eq "geheim123"
    end

    it "is nil for an open network, even when a password was typed" do
      expect(described_class.new(password: "geheim123", open: "1").password_for_api).to be_nil
    end
  end
end
