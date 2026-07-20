# frozen_string_literal: true

# shadcn/ui-style component helpers used across all views.
module UiHelper
  BTN_BASE = "inline-flex items-center justify-center gap-2 whitespace-nowrap rounded-md text-sm " \
             "font-medium transition-colors focus-visible:outline-none focus-visible:ring-1 " \
             "focus-visible:ring-ring disabled:pointer-events-none disabled:opacity-50 " \
             "[&_svg]:pointer-events-none [&_svg]:size-4 [&_svg]:shrink-0".freeze

  BTN_VARIANTS = {
    default: "bg-primary text-primary-foreground shadow hover:bg-primary/90",
    secondary: "bg-secondary text-secondary-foreground shadow-xs hover:bg-secondary/80",
    outline: "border border-input bg-transparent shadow-xs hover:bg-accent hover:text-accent-foreground",
    ghost: "hover:bg-accent hover:text-accent-foreground",
    destructive: "bg-destructive text-destructive-foreground shadow-xs hover:bg-destructive/90",
    link: "text-primary underline-offset-4 hover:underline"
  }.freeze

  BTN_SIZES = {
    sm: "h-8 rounded-md px-3 text-xs",
    default: "h-9 px-4 py-2",
    lg: "h-10 rounded-md px-8",
    icon: "h-9 w-9"
  }.freeze

  BADGE_VARIANTS = {
    default: "border-transparent bg-primary text-primary-foreground",
    secondary: "border-transparent bg-secondary text-secondary-foreground",
    outline: "text-foreground",
    success: "border-transparent bg-emerald-600/15 text-emerald-700 dark:text-emerald-400",
    warning: "border-transparent bg-amber-500/15 text-amber-700 dark:text-amber-400",
    destructive: "border-transparent bg-destructive/15 text-destructive"
  }.freeze

  INPUT_CLASSES = "flex h-9 w-full rounded-md border border-input bg-transparent px-3 py-1 text-sm " \
                  "shadow-xs transition-colors placeholder:text-muted-foreground focus-visible:outline-none " \
                  "focus-visible:ring-1 focus-visible:ring-ring disabled:cursor-not-allowed disabled:opacity-50".freeze

  def ui_btn_classes(variant: :default, size: :default, extra: nil)
    [ BTN_BASE, BTN_VARIANTS.fetch(variant), BTN_SIZES.fetch(size), extra ].compact.join(" ")
  end

  def ui_link(text, url, variant: :default, size: :default, **opts)
    opts[:class] = [ ui_btn_classes(variant: variant, size: size), opts[:class] ].compact.join(" ")
    link_to(text, url, opts)
  end

  def ui_button(text = nil, variant: :default, size: :default, **opts, &block)
    opts[:class] = [ ui_btn_classes(variant: variant, size: size), opts[:class] ].compact.join(" ")
    block ? button_tag(opts, &block) : button_tag(text, opts)
  end

  def ui_badge(text, variant: :default, extra: nil)
    classes = [
      "inline-flex items-center rounded-md border px-2 py-0.5 text-xs font-semibold transition-colors",
      BADGE_VARIANTS.fetch(variant), extra
    ].compact.join(" ")
    content_tag(:span, text, class: classes)
  end

  def ui_status_badge(transaction)
    ui_badge(t("statuses.#{transaction.status}"), variant: transaction.status_badge_variant)
  end

  # Card with optional header. Usage:
  #   <%= ui_card(title: "Wallet", description: "...") do %> ... <% end %>
  def ui_card(title: nil, description: nil, classes: nil, &block)
    content_tag(:div, class: [ "rounded-xl border border-border bg-card text-card-foreground shadow-sm", classes ].join(" ")) do
      if title || description
        concat(content_tag(:div, class: "flex flex-col space-y-1.5 p-6") do
          concat content_tag(:h3, title, class: "font-semibold leading-none tracking-tight") if title
          concat content_tag(:p, description, class: "text-sm text-muted-foreground") if description
        end)
      end
      concat content_tag(:div, capture(&block), class: "p-6#{' pt-0' if title || description}")
    end
  end

  def ui_stat_card(label, value, hint: nil)
    ui_card do
      concat content_tag(:p, label, class: "text-sm font-medium text-muted-foreground")
      concat content_tag(:p, value, class: "mt-1 text-2xl font-bold tracking-tight")
      concat content_tag(:p, hint, class: "mt-1 text-xs text-muted-foreground") if hint
    end
  end

  def ui_input_classes
    INPUT_CLASSES
  end

  def ui_label(text, for_id = nil)
    label_tag(for_id, text, id: "#{for_id}-label", class: "text-sm font-medium leading-none")
  end

  # Cube-style custom listbox. The native select is intentionally hidden but
  # retains the submitted name/value; the visible control is keyboard-complete
  # and can be styled consistently across Windows and browser engines.
  def ui_listbox(name, options, selected:, id:, placeholder: "Select an option")
    normalized = options.map do |option|
      label, value = option.is_a?(Array) ? option : [ option, option ]
      [ label.to_s, value.to_s ]
    end
    selected = selected.to_s
    initial_label = normalized.find { |_, value| value == selected }&.first || placeholder

    content_tag(:div, class: "relative", data: { controller: "listbox", listbox_placeholder_value: placeholder }) do
      concat(content_tag(:button, type: "button", class: "#{INPUT_CLASSES} items-center justify-between gap-2 text-left",
                                   data: { listbox_target: "button", action: "click->listbox#toggle keydown->listbox#onButtonKeydown" },
                                   aria: { haspopup: "listbox", expanded: "false", labelledby: "#{id}-label #{id}-value", controls: "#{id}-listbox" }) do
        concat(content_tag(:span, initial_label, id: "#{id}-value", class: "min-w-0 flex-1 truncate", data: { listbox_target: "label" }))
        concat(tag.svg(xmlns: "http://www.w3.org/2000/svg", fill: "none", viewBox: "0 0 24 24", stroke: "currentColor", "stroke-width": 2, class: "size-4 shrink-0", "aria-hidden": true) do
          tag.path("stroke-linecap": "round", "stroke-linejoin": "round", d: "m6 9 6 6 6-6")
        end)
      end)
      concat(content_tag(:div, class: "absolute left-0 right-0 z-50 mt-1 hidden overflow-hidden rounded-lg border border-border bg-popover shadow-lg", data: { listbox_target: "panel" }) do
        content_tag(:ul, id: "#{id}-listbox", role: "listbox", class: "max-h-60 overflow-y-auto py-1", aria: { labelledby: "#{id}-label" }) do
          safe_join(normalized.map do |label, value|
            content_tag(:li, label, role: "option", tabindex: "-1",
                                    class: "cursor-pointer px-3 py-2 text-sm transition-colors hover:bg-accent hover:text-accent-foreground focus:bg-accent focus:text-accent-foreground focus:outline-none aria-selected:bg-accent aria-selected:font-medium",
                                    data: { listbox_target: "option", value: value, label: label, action: "click->listbox#select keydown->listbox#onPanelKeydown" },
                                    aria: { selected: (value == selected).to_s })
          end)
        end
      end)
      concat(select_tag(name, options_for_select(normalized, selected), id: id, class: "hidden", tabindex: "-1",
                  aria: { hidden: true }, data: { listbox_target: "select" }))
    end
  end

  def ui_nav_icon(name)
    paths = {
      dashboard: "M3 13h7V3H3v10Zm0 8h7v-6H3v6Zm11 0h7V11h-7v10Zm0-18v6h7V3h-7Z",
      wallet: "M3 7a3 3 0 0 1 3-3h12a3 3 0 0 1 3 3v2H6a2 2 0 0 0 0 4h15v4a3 3 0 0 1-3 3H6a3 3 0 0 1-3-3V7Zm15 6h3v-4h-3a2 2 0 1 0 0 4Z",
      transactions: "M7 3v18M17 3v18M3 8h18M3 16h18",
      chart: "M4 19V5m0 14h16M8 16v-5m4 5V7m4 9v-3",
      profile: "M20 21a8 8 0 0 0-16 0m8-10a4 4 0 1 0 0-8 4 4 0 0 0 0 8Z",
      activity: "M3 12h4l3-8 4 16 3-8h4",
      logs: "M5 4h14v16H5zM8 8h8M8 12h8M8 16h5",
      webhook: "M12 3a4 4 0 0 0-4 4c0 1.1.45 2.1 1.17 2.83A4 4 0 1 0 14.17 15 4 4 0 1 0 12 3Zm0 4v.01M8.5 14.5l.01.01M15.5 14.5l.01.01",
      simulator: "M5 5h14v14H5zM9 9l6 3-6 3V9Z"
    }
    tag.svg(xmlns: "http://www.w3.org/2000/svg", fill: "none", viewBox: "0 0 24 24", stroke: "currentColor", "stroke-width": 1.8, class: "size-5 shrink-0", "aria-hidden": true) do
      tag.path("stroke-linecap": "round", "stroke-linejoin": "round", d: paths.fetch(name))
    end
  end

  # Definition-list row used on detail pages.
  def ui_dl_row(label, value, copy: nil)
    content_tag(:div, class: "flex items-center justify-between gap-4 border-b border-border py-2 last:border-0") do
      concat content_tag(:dt, label, class: "text-sm text-muted-foreground")
      concat(content_tag(:dd, class: "flex items-center gap-1 text-sm font-medium") do
        concat content_tag(:span, (value.presence || "—"), class: "break-all text-right")
        concat ui_copy_button(copy) if copy.present?
      end)
    end
  end

  def ui_alert(message = nil, variant: :default, &block)
    styles = {
      default: "border-border bg-card text-card-foreground",
      destructive: "border-destructive/50 text-destructive dark:border-destructive",
      info: "border-sky-500/50 bg-sky-500/10 text-sky-700 dark:text-sky-300"
    }
    content_tag(:div, class: "rounded-lg border px-4 py-3 text-sm #{styles.fetch(variant)}") do
      block ? capture(&block) : message
    end
  end

  def ui_copy_button(value, label: nil)
    label ||= t("actions.copy")
    content_tag(:button, type: "button", class: ui_btn_classes(variant: :ghost, size: :icon),
                         title: label,
                         data: { controller: "clipboard", clipboard_value: value, action: "clipboard#copy" }) do
      tag.svg(xmlns: "http://www.w3.org/2000/svg", fill: "none", viewBox: "0 0 24 24",
              "stroke-width": 1.5, stroke: "currentColor", class: "size-4", data: { clipboard_target: "icon" }) do
        tag.path("stroke-linecap": "round", "stroke-linejoin": "round",
                 d: "M15.75 17.25v3.375c0 .621-.504 1.125-1.125 1.125h-9.75a1.125 1.125 0 0 1-1.125-1.125V7.875c0-.621.504-1.125 1.125-1.125H6.75a9.06 9.06 0 0 1 1.5.124m7.5 10.376h3.375c.621 0 1.125-.504 1.125-1.125V11.25c0-4.46-3.243-8.161-7.5-8.876a9.06 9.06 0 0 0-1.5-.124H9.375c-.621 0-1.125.504-1.125 1.125v3.5m7.5 10.375H9.375a1.125 1.125 0 0 1-1.125-1.125v-9.25")
      end
    end
  end
end
