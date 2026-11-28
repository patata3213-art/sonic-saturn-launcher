extends SceneTree

func _initialize():
	var args:=OS.get_cmdline_user_args()
	var key:=OS.get_environment("SATURN_RELEASE_PASSWORD").to_lower()
	if args.size()!=2 or key.is_empty():
		printerr("Set SATURN_RELEASE_PASSWORD and pass input and output filenames.")
		quit(1)
		return
	var input:=FileAccess.open(args[0],FileAccess.READ)
	if input==null:
		quit(1)
		return
	var data:=input.get_buffer(input.get_length())
	if args[1].ends_with(".gz.k4"):
		data=data.compress(FileAccess.COMPRESSION_GZIP)
	var encrypted:=FileAccess.open_encrypted_with_pass(args[1],FileAccess.WRITE,key)
	if encrypted==null:
		quit(1)
		return
	encrypted.store_buffer(data)
	encrypted.close()
	quit()
