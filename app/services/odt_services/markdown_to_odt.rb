class OdtServices::MarkdownToOdt < ApplicationService
  def initialize(markdown)
    @markdown = markdown
  end

  def call
    if @markdown.blank?
      raise "Cannot generate ODT from empty content"
    end

    input_file = Tempfile.new(["odt_export", ".md"])
    output_file = Tempfile.new(["odt_export", ".odt"], binmode: true)

    begin
      input_file.write(@markdown)
      input_file.close

      success = system(
        "pandoc", "-f", "markdown", "-t", "odt", "-V", "mainfont=Arial",
        "-o", output_file.path, input_file.path
      )

      if !success
        raise "Pandoc conversion failed. Please ensure pandoc is installed."
      end

      output_file.rewind
      content = output_file.read

      if content.empty?
        raise "Pandoc generated empty ODT file"
      end

      content
    ensure
      input_file.unlink
      output_file.close
      output_file.unlink
    end
  end
end
