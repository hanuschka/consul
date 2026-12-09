module CsvServices
  module FormulaGuard
    def sanitize_for_csv(value)
      value.to_s.gsub(/^[=+@-]/, "^")
    end
  end
end
