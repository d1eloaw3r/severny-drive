extends ColorRect

signal page(step: int)
signal select
signal back

# A 168 x 46 dot matrix. Each glyph holds five columns of seven bits.
const GLYPHS={
	"0":"3e5149453e","1":"00427f4000","2":"4261514946","3":"2141454b31",
	"4":"1814127f10","5":"2745454539","6":"3c4a494930","7":"0171090503",
	"8":"3649494936","9":"064949291e",":":"0036360000","/":"2010080402",
	".":"0060600000","-":"0808080808","+":"08083e0808",",":"0050300000",
	"А":"7e1111117e","Б":"7f49494931","В":"7f49494936","Г":"7f01010101",
	"Д":"603e21217f","Е":"7f49494941","Ё":"7c55545544","Ж":"77087f0877",
	"З":"2241494936","И":"7f1008047f","Й":"7c2112097c","К":"7f08142241",
	"Л":"403e01017f","М":"7f020c027f","Н":"7f0808087f","О":"3e4141413e",
	"П":"7f0101017f","Р":"7f09090906","С":"3e41414122","Т":"01017f0101",
	"У":"070848483f","Ф":"0e117f110e","Х":"6314081463","Ц":"3f20203f60",
	"Ч":"070808087f","Ш":"7f407f407f","Щ":"3f203f207f","Ъ":"017f484830",
	"Ы":"7f4830007f","Ь":"7f48484830","Э":"224149493e","Ю":"7f083e413e",
	"Я":"461909097f","A":"7e1111117e","B":"7f49494936","C":"3e41414122",
	"D":"7f4141221c","E":"7f49494941","F":"7f09090901","G":"3e4141497a",
	"H":"7f0808087f","I":"00417f4100","L":"7f40404040","M":"7f020c027f",
	"N":"7f0408107f","P":"7f09090906","R":"7f09192946","S":"2649494932",
	"T":"01017f0101","V":"1f2040201f","W":"3f4038403f","X":"6314081463"
}
var matrix = Image.create(168,46,false,Image.FORMAT_L8)
var lcd = ImageTexture.create_from_image(matrix)
var button = -1
var tap = 0.
var blink = 0.
var beep

func _ready():
	size = Vector2(810,502)
	pivot_offset = Vector2(404,247)
	material = ShaderMaterial.new()
	material.shader = load("res://menu/pager.gdshader")
	material.set_shader_parameter("lcd",lcd)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if DisplayServer.get_name()!="headless": setup_beep()
	engraving("С Е В Е Р Н Ы Й",21,343)
	engraving("A L P H A    •    4 2",11,371)

func setup_beep():
	beep=AudioStreamPlayer.new()
	add_child(beep)
	var bytes=PackedByteArray()
	bytes.resize(2900)
	for i in 1450:
		var amp = minf(1.,i/48.) * pow(1.-i/1450.,2.)
		bytes.encode_s16(i*2,roundi(16000.*amp*sin(i*TAU*1470./24000.)))
	var wav=AudioStreamWAV.new()
	wav.format=AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate=24000
	wav.data=bytes
	beep.stream=wav
	beep.volume_db=-17.

func engraving(title,px,y):
	var label=Label.new()
	label.text=title
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.size=Vector2(268,15)
	label.position=Vector2(125,y)
	label.add_theme_font_size_override("font_size",px)
	label.modulate=Color("b49762")
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(label)

func ink(x,y,w,h):
	matrix.fill_rect(Rect2i(x,y,w,h),Color.WHITE)

func write(s,x,y,scale=1):
	for letter in s:
		var glyph=GLYPHS.get(letter,"0000000000")
		for i in 5:
			var bits=glyph.substr(2*i,2).hex_to_int()
			for j in 7:
				if bits & (1<<j): ink(x+scale*i,y+scale*j,scale,scale)
		x+=6*scale

func center(s,y,scale):
	write(s,roundi(84.-(s.length()*6-1)*scale*.5),y,scale)

func load_progress(fraction):
	matrix.fill(Color.BLACK)
	center("ЗАГРУЗКА",10,2)
	for j in 18:
		ink(22+j*7,31,5,4 if j<roundi(fraction*18.) else 1)
	lcd.update(matrix)

func show_page(title,sub,index,count):
	matrix.fill(Color.BLACK)
	for j in 4: ink(5+j*3,9-2*j,2,2+j*2)
	ink(21,4,12,1)
	ink(21,10,12,1)
	for i in 2:
		ink(21+i*11,5,1,5)
		for j in 4: ink(22+j if i==0 else 31-j,5+j,1,1)
	write("%02d/%02d"%[index+1,count],40,4)
	write("23:42",106,4)
	ink(143,3,18,1)
	ink(143,10,18,1)
	ink(143,4,1,6)
	ink(160,4,1,6)
	ink(161,5,2,4)
	for j in 3: ink(145+j*5,5,4,4)
	ink(5,13,158,1)
	for j in 6:
		ink(5+j,27-j,1,1+j*2)
		ink(162-j,27-j,1,1+j*2)
	if sub.is_empty():
		center(title,21,2 if title.length()<=12 else 1)
	else:
		center(title,18,1)
		center(sub,30,1)
	for j in count:
		ink(84-5*count+10*j,40,8,3 if j==index else 1)
	lcd.update(matrix)
	blink=.24

func hit(point):
	var p=get_global_transform_with_canvas().affine_inverse()*point-Vector2(80,70)
	if Rect2(329,232,284,100).has_point(p):
		return 0 if p.x<415. else (2 if p.x>524. else 1)
	if Rect2(42,44,564,162).has_point(p):
		return 0 if p.x<110 else (2 if p.x>538 else 1)
	return -1

func _process(dt):
	if not is_processing_input(): return
	tap=maxf(0.,tap-dt)
	blink=maxf(0.,blink-dt)
	var over=hit(get_viewport().get_mouse_position())
	material.set_shader_parameter("hover",over)
	material.set_shader_parameter("held",button if tap>0 else -1)
	material.set_shader_parameter("pulse",blink*4.)
	material.set_shader_parameter("change",maxf(0.,blink-.15)*9.)
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if over>=0 else Input.CURSOR_ARROW)

func press(id):
	button=id
	tap=.11
	if beep:
		beep.pitch_scale=1.16 if id==1 else (.76 if id==0 else .92)
		beep.play()
	match id:
		0: page.emit(-1)
		2: page.emit(1)
		1: select.emit()
		_: back.emit()

func _input(e):
	if not is_visible_in_tree(): return
	var id=-1
	if e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP: id=0
			MOUSE_BUTTON_WHEEL_DOWN: id=2
			MOUSE_BUTTON_LEFT: id=hit(e.position)
			MOUSE_BUTTON_RIGHT: id=3
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode if e.physical_keycode else e.keycode:
			KEY_LEFT,KEY_UP,KEY_A,KEY_W: id=0
			KEY_RIGHT,KEY_DOWN,KEY_D,KEY_S: id=2
			KEY_ENTER,KEY_KP_ENTER,KEY_SPACE: id=1
			KEY_ESCAPE,KEY_BACKSPACE: id=3
	if id!=-1:
		get_viewport().set_input_as_handled()
		press(id)
