extends Node2D

# Five columns of seven bits per glyph, low bit at the top.
const FONT=[
	[62,65,65,65,62], [0,66,127,64,0], [98,81,73,73,70],
	[34,65,73,73,54], [24,20,18,127,16], [39,69,69,69,57],
	[62,73,73,73,50], [1,113,9,5,3], [54,73,73,73,54],
	[38,73,73,73,62], [0,0,54,0,0], [0,0,96,0,0]
]
var start=Time.get_unix_time_from_datetime_string("2003-12-28T23:42:00")
var elapsed=-1
var lines=[]

func _ready():
	get_viewport().size_changed.connect(queue_redraw)

func set_time(seconds):
	if elapsed==seconds: return
	elapsed=seconds
	var t=Time.get_datetime_dict_from_unix_time(start+elapsed)
	lines=["%02d:%02d:%02d" % [t.hour,t.minute,t.second],
		"%02d.%02d.%04d" % [t.day,t.month,t.year]]
	queue_redraw()

func _draw():
	var size=get_viewport_rect().size
	var unit=maxi(1,roundi(size.y/360.))
	for row in lines.size():
		var line=lines[row]
		var pos=(size*.952).round()-Vector2(line.length()*6,17-row*10)*unit
		var cells:Array[Rect2]=[]
		for i in line.length():
			var glyph=FONT[10 if line[i]==":" else (11 if line[i]=="." else int(line[i]))]
			for x in 5:
				for y in 7:
					if glyph[x] & (1<<y):
						cells.append(Rect2(pos+Vector2(i*6+x,y)*unit,Vector2.ONE*unit))
		for cell in cells: draw_rect(cell.grow(unit*.4),Color(0,0,0,.46))
		for cell in cells: draw_rect(cell,Color("ffbf70e6"))
