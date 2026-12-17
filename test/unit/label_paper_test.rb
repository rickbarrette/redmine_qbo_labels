#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

require File.expand_path('../test_helper', __dir__)

# Rolls running out and coming back, paper counted per job, and the usage figures (LabelPaperUsage)
class LabelPaperTest < ActiveSupport::TestCase
  include QboLabelsTestHelper
  fixtures :users

  def setup
    LabelPaperEvent.delete_all
    LabelPrintDay.delete_all
    @printer, = create_printer
  end

  def print!(mm, pieces: 1, printer: @printer)
    create_job(printer, status: 'printing').finish!(printed: true, paper_mm: mm, pieces: pieces)
  end

  def test_a_printed_job_adds_its_paper_to_the_roll_the_totals_and_the_day
    print!(64)
    print!(100, pieces: 2)
    @printer.reload
    assert_equal [164, 3, 164, 3], [@printer.roll_paper_mm, @printer.roll_pieces, @printer.paper_mm_total, @printer.pieces_total]
    assert @printer.roll_started_at
    day = LabelPrintDay.find_by(label_printer: @printer, day: Date.current)
    assert_equal [2, 3, 164], [day.prints, day.pieces, day.paper_mm]
    assert_equal 100, LabelJob.order(:id).last.paper_mm
  end

  def test_a_job_counts_at_most_10m_and_100_pieces
    print!(50_000, pieces: 500)
    assert_equal [10_000, 100], @printer.reload.slice(:roll_paper_mm, :roll_pieces).values
  end

  def test_failed_jobs_and_old_agents_count_nothing
    create_job(@printer, status: 'printing').finish!(printed: false, error: 'Error: No media', paper_mm: 64, pieces: 1)
    create_job(@printer, status: 'printing').finish!(printed: true) # an agent before 2026.12.1
    assert_equal 0, @printer.reload.paper_mm_total
    assert_equal 0, LabelPrintDay.count
  end

  def test_running_out_then_paper_back_is_a_new_roll
    @printer.paper_reported!('ok')
    assert_equal 0, LabelPaperEvent.count # the first report only sets the state
    3.times { print!(10_000, pieces: 100) }
    @printer.reload.paper_reported!('out')
    assert_equal 'out', @printer.paper_state
    out = LabelPaperEvent.last
    assert_equal ['out', 30_000, 300], [out.kind, out.roll_paper_mm, out.roll_pieces]

    @printer.paper_reported!('out') # again: nothing new
    @printer.paper_reported!('unknown')
    assert_equal 1, LabelPaperEvent.count

    @printer.paper_reported!('ok')
    @printer.reload
    assert_equal ['out', 'loaded'], LabelPaperEvent.order(:id).pluck(:kind)
    assert_equal 30_000, LabelPaperEvent.last.roll_paper_mm
    assert_equal [0, 0, 1], [@printer.roll_paper_mm, @printer.roll_pieces, @printer.rolls_used]
  end

  def test_running_low_is_recorded_but_isnt_a_new_roll
    @printer.paper_reported!('ok')
    @printer.paper_reported!('low')
    @printer.paper_reported!('ok')
    assert_equal ['low'], LabelPaperEvent.pluck(:kind)
    assert_equal 0, @printer.reload.rolls_used
  end

  def test_new_roll_by_hand
    print!(5_000)
    @printer.reload.new_roll!(user: User.find(1))
    event = LabelPaperEvent.last
    assert_equal ['replaced', 5_000, User.find(1)], [event.kind, event.roll_paper_mm, event.user]
    assert_equal [0, 1], [@printer.reload.roll_paper_mm, @printer.rolls_used]
  end

  def test_roll_length_is_nominal_until_rolls_run_out_then_measured
    usage = LabelPaperUsage.new(@printer)
    assert_equal 30_480, usage.roll_mm
    assert_not usage.roll_measured?
    receipt, = create_printer(name: 'Front desk', kind: 'receipt')
    assert_equal 70_100, LabelPaperUsage.new(receipt).roll_mm

    # Rolls that ran out: their average. A short one (left over from before tracking) and one swapped early don't count.
    [28_000, 30_000, 2_000].each do |mm|
      @printer.paper_events.create!(kind: 'loaded', roll_paper_mm: mm)
    end
    @printer.paper_events.create!(kind: 'replaced', roll_paper_mm: 10_000)
    usage = LabelPaperUsage.new(@printer.reload)
    assert usage.roll_measured?
    assert_equal 29_000, usage.roll_mm
  end

  def test_rate_rolls_a_month_days_left_and_months
    travel_to Time.zone.local(2026, 12, 17, 12) do
      LabelPrintDay.create!(label_printer: @printer, day: Date.new(2026, 11, 20), prints: 10, pieces: 10, paper_mm: 1_000)
      LabelPrintDay.create!(label_printer: @printer, day: Date.new(2026, 12, 17), prints: 20, pieces: 25, paper_mm: 2_000)
      @printer.paper_events.create!(kind: 'loaded', roll_paper_mm: 30_480, created_at: Time.zone.local(2026, 12, 2))
      @printer.update_columns(roll_paper_mm: 15_240)
      usage = LabelPaperUsage.new(@printer.reload)
      # 28 days since printing was first counted: 3000mm / 28 a day
      assert_equal 28, usage.rate_days
      assert_in_delta 107.1, usage.mm_per_day, 0.1
      assert_equal 0.1, usage.rolls_per_month
      assert_equal 50, usage.roll_used_percent
      assert_equal 142, usage.days_left_on_roll # (30480 - 15240) / 107.1
      months = usage.months
      assert_equal [Date.new(2026, 12, 1), Date.new(2026, 11, 1)], months.pluck(:month)
      assert_equal({ month: Date.new(2026, 12, 1), prints: 20, pieces: 25, paper_mm: 2_000, rolls: 1 }, months.first)
      json = usage.as_json
      assert_equal '2026-12', json[:months].first[:month]
      assert_equal 50, json[:roll][:used_percent]
    end
  end

  def test_nothing_printed_yet
    usage = LabelPaperUsage.new(@printer)
    assert_nil usage.mm_per_day
    assert_nil usage.rolls_per_month
    assert_nil usage.days_left_on_roll
    assert_equal [], usage.months
  end
end
