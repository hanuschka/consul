module PdfServices
  module Fonts
    FONTS_DIR = Rails.root.join("app/assets/fonts/custom")
    FONT = "Asap".freeze
    FALLBACK_FONT = "NotoSans".freeze

    private

      def setup_fonts(pdf)
        pdf.font_families.update(
          FONT => {
            normal: FONTS_DIR.join("Asap-Regular.ttf"),
            bold: FONTS_DIR.join("Asap-Bold.ttf"),
            italic: FONTS_DIR.join("Asap-Italic.ttf"),
            bold_italic: FONTS_DIR.join("Asap-BoldItalic.ttf")
          },
          FALLBACK_FONT => {
            normal: FONTS_DIR.join("NotoSans-Regular.ttf"),
            bold: FONTS_DIR.join("NotoSans-Bold.ttf"),
            italic: FONTS_DIR.join("NotoSans-Regular.ttf"),
            bold_italic: FONTS_DIR.join("NotoSans-Bold.ttf")
          }
        )
        pdf.font FONT
        pdf.fallback_fonts [FALLBACK_FONT]
      end

      def printable(pdf, text)
        fonts = [pdf.find_font(FONT), pdf.find_font(FALLBACK_FONT)]

        text.to_s.each_char.select do |char|
          char.match?(/\s/) || fonts.any? { |font| font.glyph_present?(char) }
        end.join
      end
  end
end
