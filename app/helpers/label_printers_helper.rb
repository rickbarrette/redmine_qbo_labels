module LabelPrintersHelper
  # "QL-820NWB, 192.168.0.100"
  def label_printer_found_label(found)
    label = "#{found['name']}, #{found['host']}"
    found['missing'] ? "#{label} (#{l(:label_qbo_labels_printer_missing)})" : label
  end
end
