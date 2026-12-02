extends SceneTree

func _initialize():
	var args := OS.get_cmdline_user_args()
	var key := OS.get_environment("SATURN_RELEASE_PASSWORD").to_lower()
	if args.size() != 4 or key.is_empty():
		printerr("Provide the configured release credential and four file arguments.")
		quit(1)
		return
	var control := FileAccess.open_encrypted_with_pass(args[0], FileAccess.READ, key)
	if not control or not control.get_as_text().begins_with("SONIC-SATURN"):
		printerr("Release credential does not match the published channel.")
		quit(1)
		return
	control.close()
	var plain := FileAccess.open(args[2], FileAccess.READ)
	if not plain or plain.get_length() == 0:
		printerr("Source is unreadable or empty.")
		quit(1)
		return
	var data := plain.get_buffer(plain.get_length())
	plain.close()
	if args[1] == "encode":
		var encoded := FileAccess.open_encrypted_with_pass(args[3], FileAccess.WRITE, key)
		if not encoded:
			printerr("Could not write encrypted destination.")
			quit(1)
			return
		encoded.store_buffer(data)
		encoded.close()
	elif args[1] != "verify":
		quit(1)
		return
	var check := FileAccess.open_encrypted_with_pass(args[3], FileAccess.READ, key)
	if not check or check.get_length() != data.size() or check.get_buffer(data.size()) != data:
		printerr("Legacy decryption did not reproduce the source bytes.")
		quit(1)
		return
	quit(0)
