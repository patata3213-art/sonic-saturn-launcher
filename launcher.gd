extends Control

const VERSION := "1.0.2"
var home := OS.get_executable_path().get_base_dir()
var live := ""
var stage := ""
var backup := ""
var http := HTTPRequest.new()
var lock := TCPServer.new()
var status := Label.new()
var password := LineEdit.new()
var bar := ProgressBar.new()
var action := Button.new()
var offline := Button.new()
var refresh := Button.new()
var remote := {}
var local := {}
var config := ConfigFile.new()
var channel := ""
var website := ""
var total := 0
var completed := 0
var busy := false
var request_error := ""

func _ready():
	if OS.has_feature("editor"):
		home=ProjectSettings.globalize_path("user://")
	live=home.path_join("Gioco")
	stage=home.path_join(".Gioco-update")
	backup=home.path_join(".Gioco-previous")
	get_window().min_size=Vector2i(640,360)
	var scene:=preload("res://radiant/backdrop.gd").new()
	add_child(scene)
	scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scene.anchor_left=.40
	var panel:=ColorRect.new()
	panel.color=Color("#10132b")
	add_child(panel)
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.anchor_right=.405
	var stripe:=ColorRect.new()
	stripe.color=Color("#7ae0da")
	panel.add_child(stripe)
	stripe.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	stripe.offset_left=-3
	stripe.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var content:=CenterContainer.new()
	panel.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left=22
	content.offset_right=-22
	content.use_top_left=false
	var box:=VBoxContainer.new()
	content.add_child(box)
	box.custom_minimum_size.x=320
	box.add_theme_constant_override("separation",10)
	var font:=SystemFont.new()
	font.font_names=PackedStringArray(["Arial Black","DejaVu Sans"])
	font.font_weight=900
	font.font_italic=true
	for word in ["SONIC","SATURN"]:
		var title:=Label.new()
		title.text=word
		title.add_theme_font_override("font",font)
		title.add_theme_font_size_override("font_size",60 if word=="SONIC" else 34)
		title.add_theme_color_override("font_color",Color.WHITE if word=="SONIC" else Color("#ffda65"))
		box.add_child(title)
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y=54
	box.add_child(status)
	password.placeholder_text="Password del gioco"
	password.secret=true
	box.add_child(password)
	box.add_child(bar)
	box.add_child(action)
	action.custom_minimum_size.y=45
	for state in ["normal","hover","pressed","disabled"]:
		var style:=StyleBoxFlat.new()
		style.bg_color={"normal":Color("#ffd464"),"hover":Color("#ffe49a"),"pressed":Color("#ffbf47"),"disabled":Color("#9693a4")}[state]
		action.add_theme_stylebox_override(state,style)
		action.add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",Color("#11142c"))
	action.add_theme_font_override("font",font)
	action.pressed.connect(primary)
	box.add_child(offline)
	offline.text="Gioca offline"
	offline.pressed.connect(play)
	var row:=HBoxContainer.new()
	box.add_child(row)
	for item in [[refresh,"Ricontrolla",check],[Button.new(),"Apri cartella",func(): OS.shell_open(live if DirAccess.dir_exists_absolute(live) else home)],[Button.new(),"Sito",func(): OS.shell_open(website)]]:
		var btn:Button=item[0]
		row.add_child(btn)
		btn.text=item[1]
		btn.flat=true
		btn.pressed.connect(item[2])
	add_child(http)
	http.use_threads=true
	http.timeout=90
	config.load(home.path_join("canale.cfg"))
	channel=str(config.get_value("github","raw","https://raw.githubusercontent.com/patata3213-art/sonic-saturn-launcher/distribution")).trim_suffix("/")
	website=config.get_value("github","site","https://patata3213-art.github.io/sonic-saturn-launcher/")
	if lock.listen(32000+posmod(home.to_lower().hash(),20000),"127.0.0.1")!=OK:
		status.text="È già aperto un launcher per questa cartella."
		action.disabled=true
		refresh.disabled=true
		offline.disabled=true
		return
	if not DirAccess.dir_exists_absolute(live) and DirAccess.dir_exists_absolute(backup):
		DirAccess.rename_absolute(backup,live)
	local=read_manifest(live)
	var saved := ConfigFile.new()
	if FileAccess.file_exists(live+"/password.cfg") and saved.load(live+"/password.cfg")==OK:
		password.text=saved.get_value("accesso","password","")
	check()

func read_manifest(dir:String)->Dictionary:
	if FileAccess.file_exists(dir+"/version.json"):
		var data=JSON.parse_string(FileAccess.get_file_as_string(dir+"/version.json"))
		if valid(data):return data
	return {}

func valid_version(value)->bool:
	if not value is String or value.is_empty():return false
	for part in value.split("."):
		if part.is_empty() or not part.is_valid_int() or part.begins_with("-") or part.begins_with("+"):return false
	return true

func compare(a:String,b:String)->int:
	var x=a.split(".")
	var y=b.split(".")
	for i in maxi(x.size(),y.size()):
		var diff=(int(x[i]) if i<x.size() else 0)-(int(y[i]) if i<y.size() else 0)
		if diff!=0:return signi(diff)
	return 0

func safe_file(value)->bool:
	if not value is String or not value.ends_with(".k4"):return false
	for part in value.split("/"):
		if not part.is_valid_filename() or part=="." or part=="..":return false
	return true

func valid(d)->bool:
	if not d is Dictionary or not valid_version(d.get("version")) or not valid_version(d.get("base")):return false
	if not d.get("runtime") is float and not d.get("runtime") is int:return false
	if not safe_file(d.get("exe")) or not safe_file(d.get("pck")) or not d.get("patches") is Array:return false
	var last:String=d.base
	for patch in d.patches:
		if not patch is Dictionary or not valid_version(patch.get("version")) or not safe_file(patch.get("file")):return false
		if compare(patch.version,last)<=0:return false
		last=patch.version
	return compare(last,d.version)==0

func entries(d:Dictionary)->Array:
	var files=[["Gioco.exe",d.exe],["Gioco.pck",d.pck]]
	for p in d.patches:files.append(["patches/"+p.version+".pck",p.file])
	return files

func playable()->bool:
	if local.is_empty():return false
	for f in entries(local):
		if not FileAccess.file_exists(live+"/"+f[0]):return false
	return true

func need(f:Array)->bool:
	if local.is_empty() or remote.runtime!=local.runtime or not FileAccess.file_exists(live+"/"+f[0]):return true
	if f[0]=="Gioco.exe":return false
	if local.base!=remote.base:return true
	return not entries(local).has(f)

func changed()->bool:
	if remote.is_empty():return false
	if local.is_empty():return true
	# A launcher announcement or release note alone does not update the game.
	for field in ["version","base","runtime","patches"]:
		if local[field]!=remote[field]:return true
	for f in entries(remote):
		if need(f):return true
	return false

func draw_state(message:String):
	busy=false
	status.text=message
	var update:=changed()
	action.text=("AGGIORNA" if playable() else "INSTALLA") if update else "GIOCA"
	action.disabled=not update and not playable()
	offline.visible=playable() and update
	offline.disabled=false
	refresh.disabled=false
	password.visible=update
	bar.visible=false

func working(message:String):
	busy=true
	status.text=message
	action.disabled=true
	offline.disabled=true
	refresh.disabled=true

func request(file:String,method:int=HTTPClient.METHOD_GET,destination:String="")->Array:
	http.download_file=destination
	var url:=channel+"/"+file+"?t="+str(int(Time.get_unix_time_from_system()))
	var start_error:=http.request(url,[],method)
	if start_error!=OK:
		request_error=error_string(start_error)
		return []
	var reply:Array=await http.request_completed
	if reply[0]!=HTTPRequest.RESULT_SUCCESS or reply[1]!=200:
		request_error="HTTP %d, rete %d" % [reply[1],reply[0]]
		if reply[0]==HTTPRequest.RESULT_TIMEOUT:request_error="tempo di attesa scaduto"
		if reply[0]==HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN or reply[0]==HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR:
			request_error="scrittura su disco fallita"
		return []
	return reply

func fetch_part(file:String,dest:String,digest:String="")->bool:
	for attempt in 3:
		if attempt>0:
			status.text="Nuovo tentativo %d/3…" % (attempt+1)
			await get_tree().create_timer(attempt).timeout
		if (await request(file,HTTPClient.METHOD_GET,dest)).is_empty():continue
		if digest.is_empty() or FileAccess.get_sha256(dest)==digest:return true
		request_error="blocco incompleto"
	return false

func download_game_file(file:String,dest:String)->bool:
	var parts:Array=remote.get("chunks",{}).get(file,[])
	if parts.is_empty():return await fetch_part(file,dest)
	var cache:=home.path_join(".saturn-download")
	if DirAccess.make_dir_recursive_absolute(cache)!=OK:
		request_error="cartella download non scrivibile"
		return false
	var assembled:=FileAccess.open(dest,FileAccess.WRITE)
	if assembled==null:
		request_error="file temporaneo non scrivibile"
		return false
	var index:=0
	for part in parts:
		index+=1
		var digest:=str(part.hash)
		if digest.length()!=64 or not digest.is_valid_hex_number(false):
			request_error="manifest dei blocchi non valido"
			return false
		var path:=cache.path_join(digest)
		status.text="Download di %s · blocco %d/%d" % [file,index,parts.size()]
		if not FileAccess.file_exists(path) or FileAccess.get_sha256(path)!=digest:
			if not await fetch_part("parts/"+digest,path,digest):return false
		var bytes:=FileAccess.get_file_as_bytes(path)
		if bytes.size()!=int(part.bytes):
			request_error="dimensione del blocco errata"
			return false
		assembled.store_buffer(bytes)
		completed+=bytes.size()
	assembled.close()
	return true

func check():
	working("Controllo aggiornamenti…")
	var response:=await request("version.json")
	remote={}
	if response.is_empty():
		draw_state("Canale irraggiungibile. Versione installata "+str(local.get("version","assente"))+".")
		return
	var d=JSON.parse_string(response[3].get_string_from_utf8())
	if not valid(d):
		draw_state("Manifest del canale non valido.")
		return
	if not local.is_empty() and compare(d.version,local.version)<0:
		draw_state("La versione installata è più recente del canale.")
		return
	remote=d
	var message:="Versione "+str(d.version)+"  ·  "+str(d.get("notes",""))
	if compare(str(d.get("launcher",{}).get("version","0")),VERSION)>0:
		message+="  Nuovo launcher disponibile sul sito."
	draw_state(message)

func erase(path:String):
	var dir:=DirAccess.open(path)
	if dir==null:return
	for f in dir.get_files():dir.remove(f)
	for sub in dir.get_directories():erase(path.path_join(sub))
	DirAccess.remove_absolute(path)

func _process(_delta):
	if busy and bar.visible and total>0:
		bar.value=100.0*(completed+maxi(0,http.get_downloaded_bytes()))/total

func primary():
	if not changed():
		play()
		return
	working("Verifica accesso…")
	if password.text.is_empty():
		draw_state("Inserisci la password per installare gli aggiornamenti.")
		return
	erase(stage)
	if DirAccess.make_dir_recursive_absolute(stage+"/patches")!=OK:
		draw_state("Impossibile scrivere accanto al launcher.")
		return
	var tmp:=stage+"/download.tmp"
	if (await request("controllo.k4",HTTPClient.METHOD_GET,tmp)).is_empty():
		draw_state("Download del file di controllo non riuscito. Riprova.")
		return
	var key:=password.text.to_lower()
	var control:=FileAccess.open_encrypted_with_pass(tmp,FileAccess.READ,key)
	if control==null or not control.get_as_text().begins_with("SONIC-SATURN"):
		draw_state("Password o file di controllo non valido.")
		return
	control.close()
	var files:=entries(remote)
	total=0
	completed=0
	for f in files:
		if need(f):
			var parts:Array=remote.get("chunks",{}).get(f[1],[])
			if not parts.is_empty():
				for part in parts:total+=int(part.bytes)
				continue
			var head:=await request(f[1],HTTPClient.METHOD_HEAD)
			if head.is_empty():continue
			for h in head[2]:
				if h.to_lower().begins_with("content-length:"):total+=int(h.get_slice(":",1))
	bar.visible=true
	for f in files:
		var dest:String=stage+"/"+f[0]
		if not need(f):
			if DirAccess.copy_absolute(live+"/"+f[0],dest)!=OK:
				draw_state("Copia locale fallita. Controlla lo spazio libero.")
				return
			continue
		status.text="Download di "+f[0]+"…"
		if not await download_game_file(f[1],tmp):
			draw_state("%s · %s. Premi per riprovare." % [f[0],request_error])
			return
		var encrypted:=FileAccess.open_encrypted_with_pass(tmp,FileAccess.READ,key)
		if encrypted==null:
			draw_state("File scaricato illeggibile. Riprova.")
			return
		var data:=encrypted.get_buffer(encrypted.get_length())
		encrypted.close()
		if f[1].ends_with(".gz.k4"):
			data=data.decompress_dynamic(512*1024*1024,FileAccess.COMPRESSION_GZIP)
		var out:=FileAccess.open(dest,FileAccess.WRITE)
		if out==null or data.is_empty():
			draw_state("Scrittura o decompressione fallita.")
			return
		out.store_buffer(data)
		out.close()
		var verify:=FileAccess.open(dest,FileAccess.READ)
		if verify==null or verify.get_length()!=data.size():
			draw_state("Scrittura incompleta. Controlla lo spazio libero.")
			return
		verify.close()
		var downloaded:=FileAccess.open(tmp,FileAccess.READ)
		if not remote.get("chunks",{}).has(f[1]):completed+=downloaded.get_length()
		downloaded.close()
	DirAccess.remove_absolute(tmp)
	var saved:=ConfigFile.new()
	saved.set_value("accesso","password",key)
	if saved.save(stage+"/password.cfg")!=OK:
		draw_state("Salvataggio password fallito.")
		return
	var manifest:=FileAccess.open(stage+"/version.json",FileAccess.WRITE)
	if manifest==null:
		draw_state("Impossibile salvare la versione.")
		return
	manifest.store_string(JSON.stringify(remote))
	manifest.close()
	if read_manifest(stage)!=remote:
		draw_state("Manifest incompleto.")
		return
	erase(backup)
	if DirAccess.dir_exists_absolute(live) and DirAccess.rename_absolute(live,backup)!=OK:
		draw_state("Chiudi il gioco e riprova.")
		return
	if DirAccess.rename_absolute(stage,live)!=OK:
		DirAccess.rename_absolute(backup,live)
		draw_state("Installazione non riuscita.")
		return
	erase(home.path_join(".saturn-download"))
	local=remote.duplicate(true)
	erase(backup)
	draw_state("Installata la versione "+str(local.version)+".")

func play():
	var pid:=OS.create_process(live+"/Gioco.exe",[])
	if pid<=0:
		draw_state("Windows non riesce ad avviare Gioco.exe.")
		return
	working("Avvio di Sonic Saturn…")
	await get_tree().create_timer(1.5).timeout
	if not OS.is_process_running(pid):
		draw_state("Il gioco si è chiuso durante l’avvio.")
		return
	get_tree().quit()
