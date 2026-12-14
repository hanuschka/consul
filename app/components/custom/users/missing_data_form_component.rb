# frozen_string_literal: true

# The form that asks for what an account lacks, inside a window (Shared::GateWindowComponent):
# under a poll the postcode and the date of birth a phase asks for (Polls::GateComponent), on
# "Mein Konto" everything the mark "Es fehlen: ..." names (Users::MissingDataWindowComponent).
# It goes to account#update_missing_data (Users::MissingDataForm), which writes only what the
# account has left empty. poll_gate.js sends it in the background and draws the page again;
# without scripts it is a plain form that leads back to return_to.
class Users::MissingDataFormComponent < ApplicationComponent
  GATE = "custom.polls.detail.gate"
  FIELDS = "custom.account.missing_data.fields"
  # What a phase can ask for: these two alone stand in one line, as under a poll.
  PHASE_FIELDS = %i[plz date_of_birth].freeze
  # All fields, in rows as an address is written.
  ROWS = [%i[first_name last_name], %i[date_of_birth], %i[street_name street_number], %i[plz city_name]].freeze
  ROW_CLASSES = {
    %i[first_name last_name] => "-even",
    %i[street_name street_number] => "-street",
    %i[plz city_name] => "-town"
  }.freeze
  INPUTS = {
    first_name: { autocomplete: "given-name", maxlength: 120 },
    last_name: { autocomplete: "family-name", maxlength: 120 },
    date_of_birth: { class: "js-poll-gate-date", inputmode: "numeric", maxlength: 10, autocomplete: "bday" },
    street_name: { maxlength: 120 },
    street_number: { maxlength: 20 },
    plz: { inputmode: "numeric", pattern: "[0-9]{5}", maxlength: 5, autocomplete: "postal-code" },
    city_name: { autocomplete: "address-level2", maxlength: 120 }
  }.freeze

  # required: under a poll every field is needed to take part; on the account a part is fine.
  def initialize(fields:, return_to:, id_prefix: "poll-gate", required: true)
    @fields = fields
    @return_to = return_to
    @id_prefix = id_prefix
    @required = required
  end

  def render?
    @fields.any?
  end

  def rows
    @rows ||= if (@fields - PHASE_FIELDS).empty?
                [PHASE_FIELDS & @fields]
              else
                ROWS.map { |row| row & @fields }.reject(&:empty?)
              end
  end

  def row_class(row)
    return "-two" if row.size > 1 && (row - PHASE_FIELDS).empty?

    ROW_CLASSES[row]
  end

  def field_id(field)
    "#{@id_prefix}-#{field == :date_of_birth ? "birth" : field.to_s.dasherize}"
  end

  # The date of birth is sent as the text people write (Users::MissingDataForm reads it).
  def param(field)
    field == :date_of_birth ? :birth_date : field
  end

  def label(field)
    case field
    when :plz then t("#{GATE}.data.plz")
    when :date_of_birth then t("#{GATE}.data.birth")
    else t("#{FIELDS}.#{field}")
    end
  end

  # What a screen reader hears about the form of the entry.
  def hint(field)
    case field
    when :plz then t("#{GATE}.data.plz_format")
    when :date_of_birth then t("#{GATE}.data.birth_format")
    end
  end

  def input_options(field)
    options = INPUTS.fetch(field).merge(id: field_id(field), required: @required, autofocus: field == rows.first.first)
    options[:placeholder] = t("#{GATE}.data.birth_placeholder") if field == :date_of_birth
    options[:aria] = { describedby: "#{field_id(field)}-format" } if hint(field)
    options
  end
end
