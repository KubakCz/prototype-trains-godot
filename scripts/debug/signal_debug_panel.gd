extends DebugPanel
## Live readout for every [RailSignal] in the level, the switches for the two
## presentation questions step 3 left open, and the interlocking's settings
## ([Interlocking]) - statics, so they hold across a restart.
##
## No keys of its own, for the same reason as the turnout panel: clicking a
## signal is the player's actual interface, and the readout marks whichever line
## the mouse is on rather than one a select key walked to.

## Signals found in this group are listed, in scene-tree order.
@export var signal_group: StringName = &"signals"
## Cycled by this panel's two rows. Optional; without it they are dropped.
@export var overlay: MarkerOverlay
## Reported alongside each signal, so it is obvious which train is being held.
@export var train_group: StringName = &"trains"

var _signals: Array[RailSignal] = []


func _missing_warning() -> String:
	_collect()
	return "No signals in group '%s'." % signal_group if _signals.is_empty() else ""


func _panel_title() -> String:
	return "Signals"


func _panel_controls() -> Array[String]:
	var rows: Array[String] = []
	if overlay != null:
		rows.append(_cycle_row("signal widget", overlay.signal_style_label()))
		rows.append(_cycle_row("collapse", overlay.signal_collapse_label()))
	rows.append("locking: %s" % _on_off(Interlocking.locking_enabled))
	rows.append("auto stop: %s" % _on_off(Interlocking.auto_stop_enabled))
	rows.append(_cycle_row("put back", Interlocking.PutBack.keys()[Interlocking.put_back]))
	rows.append(_cycle_row("ctrl", Interlocking.CtrlOverride.keys()[Interlocking.ctrl_override]))
	return rows


func _panel_control_pressed(index: int) -> void:
	# The overlay's two rows come first, and only when there is an overlay.
	if overlay != null:
		match index:
			0:
				overlay.cycle_signal_style()
				return
			1:
				overlay.cycle_signal_collapse()
				return
		index -= 2
	match index:
		0:
			Interlocking.locking_enabled = not Interlocking.locking_enabled
		1:
			Interlocking.auto_stop_enabled = not Interlocking.auto_stop_enabled
		2:
			Interlocking.put_back = ((Interlocking.put_back + 1)
					% Interlocking.PutBack.size()) as Interlocking.PutBack
		3:
			Interlocking.ctrl_override = ((Interlocking.ctrl_override + 1)
					% Interlocking.CtrlOverride.size()) as Interlocking.CtrlOverride


func _collect() -> void:
	_signals.assign(get_tree().get_nodes_in_group(signal_group))


## The signal the mouse is on, from either of the two things that can be clicked:
## the floating widget, or the mast under it.
func _hovered() -> RailSignal:
	if overlay != null:
		var subject := overlay.hovered_subject() as RailSignal
		if subject != null:
			return subject
	for rail_signal in _signals:
		if rail_signal.is_pointer_over():
			return rail_signal
	return null


func _panel_lines() -> Array[String]:
	_collect()
	var lines: Array[String] = []
	var hovered := _hovered()
	for rail_signal in _signals:
		lines.append(_describe(rail_signal, rail_signal == hovered))
	return lines


## Everything needed to check a signal is wired up the way the level intended:
## what it is showing, which rail it stands on and where, which direction of
## travel it governs, and who is waiting at it.
func _describe(rail_signal: RailSignal, is_hovered: bool) -> String:
	if not rail_signal.is_usable():
		return _unconfigured(rail_signal, is_hovered)
	var line := "%s %s  %s  on %s @ %.1f m  governs %s" % [
		_mark(is_hovered),
		rail_signal.name,
		"CLEAR " if rail_signal.is_clear() else "DANGER",
		rail_signal.rail.name,
		rail_signal.signal_distance(),
		"towards end" if rail_signal.governed_direction() > 0 else "towards start",
	]
	line += _lock_text(rail_signal)
	return _with_held(line, _train_held_by(train_group,
			func(train: Train) -> bool: return train.blocking_signal == rail_signal))
