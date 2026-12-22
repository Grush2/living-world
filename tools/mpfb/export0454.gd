extends "res://identity0453.gd"

func run() -> void:
    prepare453()
    var path:=target+"../lod_review/"
    var meta: Dictionary={}
    for key: String in surfaces:
        var s: Dictionary=surfaces[key]
        var arrays: Array=s.mesh.surface_get_arrays(0)
        var file:=FileAccess.open(path+key+".raw",FileAccess.WRITE)
        file.store_buffer(arrays[0].to_byte_array())
        file.store_buffer(arrays[Mesh.ARRAY_INDEX].to_byte_array())
        meta[key]=[s.label,arrays[0].size(),arrays[Mesh.ARRAY_INDEX].size()/3]
    FileAccess.open(path+"source.json",FileAccess.WRITE).store_string(JSON.stringify(meta))
    quit()
