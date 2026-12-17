#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

class AddPaperTrackingToLabelPrinters < ActiveRecord::Migration[7.0]
  def change
    # The roll in the printer, as its agent last reported it (ok, low, out), and when that changed
    add_column :label_printers, :paper_state, :string
    add_column :label_printers, :paper_state_at, :datetime
    # Paper printed on the roll in the printer now (mm, pieces cut), and since tracking began
    add_column :label_printers, :roll_started_at, :datetime
    add_column :label_printers, :roll_paper_mm, :bigint, null: false, default: 0
    add_column :label_printers, :roll_pieces, :integer, null: false, default: 0
    add_column :label_printers, :rolls_used, :integer, null: false, default: 0
    add_column :label_printers, :paper_mm_total, :bigint, null: false, default: 0
    add_column :label_printers, :pieces_total, :bigint, null: false, default: 0

    # What each printed job used, as its agent reported it
    add_column :label_jobs, :paper_mm, :integer
    add_column :label_jobs, :pieces, :integer

    # Rolls running out, running low and being replaced, kept for good (jobs go after 30 days)
    create_table :label_paper_events do |t|
      t.references :label_printer, null: false, index: true
      t.references :user, index: false
      t.string :kind, null: false
      # The roll that ended: paper printed on it (mm) and pieces cut
      t.bigint :roll_paper_mm, null: false, default: 0
      t.integer :roll_pieces, null: false, default: 0
      t.datetime :created_at, null: false
    end

    # Each printer's printing per day, kept for good
    create_table :label_print_days do |t|
      t.references :label_printer, null: false, index: false
      t.date :day, null: false
      t.integer :prints, null: false, default: 0
      t.integer :pieces, null: false, default: 0
      t.bigint :paper_mm, null: false, default: 0
    end
    add_index :label_print_days, [:label_printer_id, :day], unique: true
  end
end
