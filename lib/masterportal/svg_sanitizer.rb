module Masterportal
  module SvgSanitizer
    SVG_NAMESPACE = "http://www.w3.org/2000/svg".freeze
    XLINK_NAMESPACE = "http://www.w3.org/1999/xlink".freeze

    ALLOWED_ELEMENTS = %w[
      svg g defs symbol use title desc style
      path rect circle ellipse line polyline polygon
      text tspan textPath image
      linearGradient radialGradient stop pattern clipPath mask marker
      filter feBlend feColorMatrix feComponentTransfer feComposite feDropShadow
      feFlood feFuncA feFuncB feFuncG feFuncR feGaussianBlur feMerge feMergeNode
      feMorphology feOffset
    ].to_set.freeze

    ALLOWED_ATTRIBUTES = %w[
      id class style transform version viewBox preserveAspectRatio overflow
      x y x1 y1 x2 y2 cx cy r rx ry fx fy fr width height d points pathLength
      dx dy rotate textLength lengthAdjust
      fill fill-opacity fill-rule stroke stroke-width stroke-linecap stroke-linejoin
      stroke-miterlimit stroke-dasharray stroke-dashoffset stroke-opacity
      opacity visibility display color vector-effect paint-order
      shape-rendering text-rendering image-rendering color-interpolation-filters
      mix-blend-mode isolation
      clip-path clip-rule mask filter marker-start marker-mid marker-end
      font-family font-size font-weight font-style font-variant letter-spacing
      word-spacing text-anchor dominant-baseline alignment-baseline baseline-shift
      text-decoration
      offset stop-color stop-opacity gradientUnits gradientTransform spreadMethod
      patternUnits patternContentUnits patternTransform clipPathUnits
      maskUnits maskContentUnits markerWidth markerHeight markerUnits refX refY orient
      filterUnits primitiveUnits in in2 result mode operator k1 k2 k3 k4 values type
      stdDeviation radius flood-color flood-opacity tableValues slope intercept
      amplitude exponent
      href
    ].to_set.freeze

    LOCAL_REFERENCE = /\A\s*#/
    EMBEDDED_RASTER_IMAGE = %r{\A\s*data:image/(png|jpe?g|gif|webp);base64,}i
    EXTERNAL_URL = /url\(\s*["']?\s*(?!#)/i
    UNSAFE_CSS = /@import|expression\s*\(|javascript:|url\(\s*["']?\s*(?!#)/i

    module_function

    def sanitize(io_or_string)
      content =
        if io_or_string.respond_to?(:read)
          io_or_string.read
        else
          io_or_string.to_s
        end

      if io_or_string.respond_to?(:rewind)
        io_or_string.rewind
      end

      root = Nokogiri::XML(content).root
      return if !svg_root?(root)

      scrub_element(root)

      root.to_xml
    end

    def svg_root?(root)
      root.present? && root.name == "svg" && root.namespace&.href == SVG_NAMESPACE
    end

    def scrub_element(element)
      element.attribute_nodes.each do |attribute|
        if !allowed_attribute?(attribute)
          attribute.remove
        end
      end

      element.children.each do |child|
        scrub_node(child)
      end
    end

    def scrub_node(node)
      if node.element?
        scrub_child_element(node)
      elsif node.text? || node.cdata?
        scrub_text(node)
      else
        node.remove
      end
    end

    def scrub_child_element(element)
      if allowed_element?(element)
        scrub_element(element)
      else
        element.remove
      end
    end

    def scrub_text(node)
      if node.parent.name == "style" && node.content.match?(UNSAFE_CSS)
        node.remove
      end
    end

    def allowed_element?(element)
      element.namespace&.href == SVG_NAMESPACE && ALLOWED_ELEMENTS.include?(element.name)
    end

    def allowed_attribute?(attribute)
      allowed_attribute_name?(attribute) && safe_attribute_value?(attribute)
    end

    def allowed_attribute_name?(attribute)
      namespace = attribute.namespace&.href

      (namespace.nil? || namespace == XLINK_NAMESPACE) && ALLOWED_ATTRIBUTES.include?(attribute.name)
    end

    def safe_attribute_value?(attribute)
      case attribute.name
      when "href"
        attribute.value.match?(LOCAL_REFERENCE) || attribute.value.match?(EMBEDDED_RASTER_IMAGE)
      when "style"
        !attribute.value.match?(UNSAFE_CSS)
      else
        !attribute.value.match?(EXTERNAL_URL)
      end
    end
  end
end
