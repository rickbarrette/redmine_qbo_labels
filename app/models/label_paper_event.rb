#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

# A roll running out, running low or being replaced on a printer, kept for good (print jobs go after 30 days).
#
#   out       the agent said the printer ran out of paper
#   low       the agent said the roll is nearly done (Star printers with a near-end sensor)
#   loaded    the paper came back after running out: a new roll, counted as used up
#   replaced  someone pressed "New roll" (a roll changed while the agent couldn't tell, e.g. a printer that doesn't
#             answer status requests, or one swapped before it ran out)
#
# roll_paper_mm and roll_pieces are what had printed on the roll when it happened.
class LabelPaperEvent < ApplicationRecord
  KINDS = %w[out low loaded replaced].freeze
  # Kinds that start a new roll
  NEW_ROLL = %w[loaded replaced].freeze

  belongs_to :label_printer
  belongs_to :user, optional: true

  validates :kind, inclusion: { in: KINDS }

  scope :recent, -> { order(created_at: :desc, id: :desc) }
  scope :new_rolls, -> { where(kind: NEW_ROLL) }

  def kind_label
    I18n.t("label_qbo_labels_paper_event_#{kind}")
  end
end
