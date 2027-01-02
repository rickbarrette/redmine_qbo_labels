# The printers, their agents' tokens, the print queue and the paper counts move to redmine_print_agents, and the old
# tables go. Undoing it brings the tables back empty, so the plugin can be removed.
class MoveToPrintAgents < ActiveRecord::Migration[7.2]
  def up
    raise 'Migrate redmine_print_agents first' unless table_exists?(:print_agents)

    RedminePrintAgents::Moves.label_printers!
    RedminePrintAgents::Moves.label_settings!
  end

  def down
    create_table(:label_printers) do |t|
      t.string :name, null: false
      t.boolean :active, null: false, default: true
      t.string :token_digest, null: false
      t.datetime :last_seen_at
      %i[last_ip agent_version printer_model printer_address printer_status].each { |column| t.string column }
      t.string :kind, null: false, default: 'label'
      t.string :paper_state
      t.datetime :paper_state_at
      t.datetime :roll_started_at
      t.bigint :roll_paper_mm, null: false, default: 0
      t.integer :roll_pieces, null: false, default: 0
      t.integer :rolls_used, null: false, default: 0
      t.bigint :paper_mm_total, null: false, default: 0
      t.bigint :pieces_total, null: false, default: 0
      t.text :found_printers
      t.string :found_printer_id, limit: 100
      t.string :picked_printer_id, limit: 100
      t.boolean :printer_fixed, null: false, default: true
      t.timestamps
    end
    add_index :label_printers, :token_digest, unique: true
    create_table(:label_jobs) do |t|
      t.references :label_printer, null: false
      t.references :user
      t.text :lines, null: false
      t.integer :copies, null: false, default: 1
      t.string :status, null: false, default: 'queued'
      t.text :error
      t.string :source_type
      t.string :source_id
      t.datetime :claimed_at
      t.datetime :finished_at
      t.binary :image, limit: 4.megabytes
      t.string :title
      t.integer :paper_mm
      t.integer :pieces
      t.timestamps
    end
    add_index :label_jobs, [:label_printer_id, :status]
    add_index :label_jobs, :created_at
    create_table(:label_paper_events) do |t|
      t.references :label_printer, null: false
      t.references :user, index: false
      t.string :kind, null: false
      t.bigint :roll_paper_mm, null: false, default: 0
      t.integer :roll_pieces, null: false, default: 0
      t.datetime :created_at, null: false
    end
    create_table(:label_print_days) do |t|
      t.references :label_printer, null: false, index: false
      t.date :day, null: false
      t.integer :prints, null: false, default: 0
      t.integer :pieces, null: false, default: 0
      t.bigint :paper_mm, null: false, default: 0
    end
    add_index :label_print_days, [:label_printer_id, :day], unique: true
  end
end
