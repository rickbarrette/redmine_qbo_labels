class AddFoundPrintersToLabelPrinters < ActiveRecord::Migration[7.2]
  def change
    change_table :label_printers, bulk: true do |t|
      # The printers the agent sees on its network (JSON: id, name, host)
      t.text :found_printers
      # The one it prints on, kept for it when it restarts, and the one picked here (ids from the list)
      t.string :found_printer_id, limit: 100
      t.string :picked_printer_id, limit: 100
      # Its PRINTER setting decides (or an older agent), so there's nothing to pick
      t.boolean :printer_fixed, null: false, default: true
    end
  end
end
