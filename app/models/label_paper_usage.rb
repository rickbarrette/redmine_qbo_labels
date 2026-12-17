#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

# A printer's paper in numbers, for Administration » Label printers » Paper and its JSON:
# how long a roll lasts, how far through the current one it is, and how fast it's used.
#
# A roll's length starts as the nominal one in the plugin's settings (Brother's 62mm roll is 30.48m). Once rolls
# have run out with the agent watching, it's their average: the paper the agent counted on each (labels plus the
# roll's feed margins, receipts without the feed to the cutter), so the estimate tunes itself to the printer.
class LabelPaperUsage
  # Rolls counted for the measured length: the latest ones that ran out (not swapped early), and only those that
  # printed at least this share of the nominal length (a roll left over from before tracking began counts less)
  MEASURED_ROLLS = 5
  MIN_SHARE_OF_NOMINAL = 0.25
  # Usage per day is the average over this many days (or since printing was first counted, if that's sooner)
  RATE_DAYS = 30
  DAYS_PER_MONTH = 30.44

  attr_reader :printer

  def initialize(printer)
    @printer = printer
  end

  def nominal_roll_mm
    RedmineQboLabels::Settings.roll_mm(printer.kind)
  end

  # Paper counted on the latest rolls that ran out, or nil before one has
  def measured_roll_mm
    lengths = printer.paper_events.where(kind: 'loaded').where('roll_paper_mm >= ?', nominal_roll_mm * MIN_SHARE_OF_NOMINAL)
                     .recent.limit(MEASURED_ROLLS).pluck(:roll_paper_mm)
    lengths.any? ? (lengths.sum / lengths.size.to_f).round : nil
  end

  def roll_mm
    @roll_mm ||= measured_roll_mm || nominal_roll_mm
  end

  def roll_measured?
    measured_roll_mm.present?
  end

  # How far through the roll in the printer, as a percentage (over 100 when it outlasts the estimate)
  def roll_used_percent
    (printer.roll_paper_mm * 100.0 / roll_mm).round
  end

  # Days of printing counted, up to RATE_DAYS
  def rate_days
    first = printer.print_days.minimum(:day)
    return 0 unless first

    [(Date.current - first).to_i + 1, RATE_DAYS].min
  end

  # Paper a day (mm), over the last RATE_DAYS days, or nil before anything printed
  def mm_per_day
    days = rate_days
    return nil if days.zero?

    printer.print_days.where(day: (Date.current - (days - 1))..Date.current).sum(:paper_mm) / days.to_f
  end

  def rolls_per_month
    rate = mm_per_day
    rate && (rate * DAYS_PER_MONTH / roll_mm).round(1)
  end

  # Days until the roll in the printer runs out at the current rate, or nil without one
  def days_left_on_roll
    rate = mm_per_day
    return nil unless rate&.positive?

    [((roll_mm - printer.roll_paper_mm) / rate).floor, 0].max
  end

  # Printing per month, newest first: { month (first day), prints, pieces, paper_mm, rolls (new rolls that month) }
  def months(limit = 12)
    rows = printer.print_days.where(day: (Date.current.beginning_of_month << (limit - 1))..)
                  .group_by { |row| row.day.beginning_of_month }
    rolls = printer.paper_events.new_rolls.where(created_at: (Date.current.beginning_of_month << (limit - 1)).beginning_of_day..)
                   .group_by { |event| event.created_at.to_date.beginning_of_month }
    (rows.keys | rolls.keys).sort.reverse.map do |month|
      days = rows.fetch(month, [])
      { month: month, prints: days.sum(&:prints), pieces: days.sum(&:pieces), paper_mm: days.sum(&:paper_mm),
        rolls: rolls.fetch(month, []).size }
    end
  end

  def as_json(*)
    {
      id: printer.id, name: printer.name, kind: printer.kind, active: printer.active,
      paper: printer.paper_state, paper_since: printer.paper_state_at,
      roll: { started_at: printer.roll_started_at, paper_mm: printer.roll_paper_mm, pieces: printer.roll_pieces,
              used_percent: roll_used_percent, days_left: days_left_on_roll },
      roll_length_mm: roll_mm, roll_length_measured: roll_measured?,
      rolls_used: printer.rolls_used, paper_mm_total: printer.paper_mm_total, pieces_total: printer.pieces_total,
      mm_per_day: mm_per_day&.round, rolls_per_month: rolls_per_month,
      months: months.map { |m| m.merge(month: m[:month].strftime('%Y-%m')) },
      events: printer.paper_events.recent.limit(20).map do |e|
        { kind: e.kind, at: e.created_at, roll_paper_mm: e.roll_paper_mm, roll_pieces: e.roll_pieces }
      end
    }
  end
end
