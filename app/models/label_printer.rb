#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

# A printer, reached through the print agent on its network. The agent signs in with a token and asks for
# print jobs every couple of seconds (LabelAgentController).
#
# A printer is a label printer (Brother QL: the part labels printed from the Print label dialog) or a receipt
# printer (Star, 80mm: prints the pictures other plugins send it, see LabelJob.queue_image).
class LabelPrinter < ApplicationRecord
  TOKEN_PREFIX = 'qbl_'
  KINDS = %w[label receipt].freeze
  # The agent counts as online when it asked for labels within this time
  ONLINE_WITHIN = 30.seconds
  # How often an agent's polls update last_seen_at (saves a write every 2 seconds)
  SEEN_RESOLUTION = 15.seconds

  has_many :label_jobs, dependent: :delete_all
  has_many :paper_events, class_name: 'LabelPaperEvent', dependent: :delete_all
  has_many :print_days, class_name: 'LabelPrintDay', dependent: :delete_all

  # The roll, as the agent reports it ('unknown' when the printer doesn't say: nothing changes)
  PAPER_STATES = %w[ok low out].freeze

  validates :name, presence: true, length: { maximum: 60 }, uniqueness: { case_sensitive: false }
  validates :token_digest, presence: true
  validates :kind, inclusion: { in: KINDS }

  scope :active, -> { where(active: true) }
  scope :sorted, -> { order(:name) }
  scope :labels, -> { where(kind: 'label') }
  scope :receipts, -> { where(kind: 'receipt') }

  MAX_FOUND_PRINTERS = 50
  serialize :found_printers, coder: JSON

  attr_reader :token

  def self.digest(token)
    Digest::SHA256.hexdigest(token.to_s)
  end

  # The active printer whose agent has this token, or nil
  def self.authenticate(token)
    return nil unless token.to_s.start_with?(TOKEN_PREFIX)

    active.find_by(token_digest: digest(token))
  end

  # Makes a new token (kept in #token until the record is reloaded) and returns it
  def generate_token
    @token = "#{TOKEN_PREFIX}#{SecureRandom.base58(32)}"
    self.token_digest = self.class.digest(@token)
    @token
  end

  def receipt?
    kind == 'receipt'
  end

  def kind_label
    I18n.t("label_qbo_labels_kind_#{kind}")
  end

  def online?
    last_seen_at.present? && last_seen_at > ONLINE_WITHIN.ago
  end

  # Records an agent's poll, and what it says about the printer when it says anything
  def seen!(ip:, agent: nil)
    changes = {}
    changes[:last_seen_at] = Time.current if last_seen_at.nil? || last_seen_at < SEEN_RESOLUTION.ago
    changes[:last_ip] = ip if ip.present? && ip != last_ip
    if agent.is_a?(Hash)
      { agent_version: 'version', printer_model: 'printer_model', printer_address: 'printer_address',
        printer_status: 'printer_status' }.each do |column, key|
        next unless agent.key?(key)

        value = agent[key].to_s.truncate(250).presence
        changes[column] = value if value != self[column]
      end
    end
    changes.merge!(found_changes(agent)) if agent.is_a?(Hash) && agent.key?('printer_fixed')
    update_columns(changes.merge(updated_at: Time.current)) if changes.any?
    paper_reported!(agent['paper']) if agent.is_a?(Hash) && agent.key?('paper')
  end

  # The printer the agent should print on: the one picked here, or the one it used last. Nil when its PRINTER setting
  # decides, or when there's none yet.
  def agent_printer_id
    picked_printer_id.presence || found_printer_id.presence unless printer_fixed?
  end

  # There are printers on the agent's network, and it can't tell which one to use. Its jobs wait meanwhile.
  def needs_pick?
    !printer_fixed? && Array(found_printers).any? && Array(found_printers).none? { |found| found['id'] == agent_printer_id } &&
      (agent_printer_id.present? || found_printers.size > 1)
  end

  # What can be picked: the printers there, and the one in use when it isn't
  def pickable_printers
    list = Array(found_printers)
    return list if agent_printer_id.nil? || list.any? { |found| found['id'] == agent_printer_id }

    list + [{ 'id' => agent_printer_id, 'name' => agent_printer_id, 'host' => printer_address, 'missing' => true }]
  end

  # The agent's word on the roll. Running out is recorded with what printed on the roll; paper coming back after
  # that is a new roll. 'unknown' (a printer that doesn't answer status requests) changes nothing.
  def paper_reported!(state)
    state = state.to_s
    return unless PAPER_STATES.include?(state) && state != paper_state

    was = paper_state
    transaction do
      if state == 'out'
        record_paper_event!('out')
      elsif was == 'out'
        start_new_roll!('loaded')
      elsif state == 'low'
        record_paper_event!('low')
      end
      update_columns(paper_state: state, paper_state_at: Time.current)
    end
  end

  # Someone says a new roll went in (Administration » Label printers » Paper)
  def new_roll!(user:)
    transaction { start_new_roll!('replaced', user: user) }
  end

  # A printed job's paper, from its agent's report: on the roll, in all, and on today's row
  def paper_used!(paper_mm:, pieces:)
    paper_mm = paper_mm.to_i.clamp(0, 10_000)
    pieces = pieces.to_i.clamp(0, 100)
    self.class.update_counters(id, roll_paper_mm: paper_mm, roll_pieces: pieces,
                                   paper_mm_total: paper_mm, pieces_total: pieces)
    LabelPrintDay.add!(self, paper_mm: paper_mm, pieces: pieces)
    update_column(:roll_started_at, Time.current) if roll_started_at.nil?
  end

  def paper_usage
    @paper_usage ||= LabelPaperUsage.new(self)
  end

  def to_s
    name
  end

  private

  # What the agent says about the printers on its network (print agent 2027.01.0 and later)
  def found_changes(agent)
    list = Array(agent['printers']).grep(Hash).first(MAX_FOUND_PRINTERS).filter_map do |found|
      { 'id' => found['id'].to_s.first(100), 'name' => found['name'].to_s.first(100), 'host' => found['host'].to_s.first(60) } if found['id'].present?
    end
    changes = { found_printers: list, printer_fixed: agent['printer_fixed'] != false }
    # A restarted agent hasn't found its printer yet: it's reminded of it
    changes[:found_printer_id] = agent['printer'].to_s.first(100) if agent['printer'].present?
    changes.reject { |column, value| self[column] == value }
  end

  def record_paper_event!(kind, user: nil)
    reload_paper_counts
    paper_events.create!(kind: kind, user: user, roll_paper_mm: roll_paper_mm, roll_pieces: roll_pieces)
  end

  def start_new_roll!(kind, user: nil)
    record_paper_event!(kind, user: user)
    update_columns(roll_paper_mm: 0, roll_pieces: 0, roll_started_at: Time.current, rolls_used: rolls_used + 1)
  end

  # The counters as stored now: jobs add to them with update_counters, which this object doesn't see
  def reload_paper_counts
    fresh = self.class.where(id: id).pick(:roll_paper_mm, :roll_pieces, :rolls_used)
    self.roll_paper_mm, self.roll_pieces, self.rolls_used = fresh if fresh
  end
end
