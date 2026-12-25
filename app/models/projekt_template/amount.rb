# A sum of money in whole euros, the way people type it: 50000, 50.000 or
# 50.000 Euro. The texts of a template add the currency themselves.
module ProjektTemplate::Amount
  FORMAT = /\A(\d{1,3}(?:[.\u00a0 ]\d{3})+|\d{1,10})(?:\s*(?:€|Euro))?\z/i

  # Nil for everything that is not a sum above zero.
  def self.parse(value)
    digits = value.to_s.strip[FORMAT, 1]
    digits && digits.delete("^0-9").to_i.nonzero?
  end

  def self.format(number)
    ActiveSupport::NumberHelper.number_to_delimited(number, delimiter: ".")
  end

  # What cannot be read stays as it was typed, so it can be shown with an error.
  def self.normalize(value)
    number = parse(value)
    number ? format(number) : value
  end
end
