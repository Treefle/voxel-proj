# Voxel Engine Diagnostic and Verification Script
# Add this to your main scene to verify all systems are working

extends Node3D

var diagnostics: Dictionary = {
	"scripts_loaded": false,
	"octree_working": false,
	"chunks_created": false,
	"mesh_generation_working": false,
	"destruction_working": false,
	"physics_working": false,
}

func _ready() -> void:
	var sep = ""
	for _i in range(60):
		sep += "="
	
	print("\n" + sep)
	print("🔧 VOXEL ENGINE DIAGNOSTIC SYSTEM")
	print(sep + "\n")
	
	# Just validate scripts exist
	test_scripts_loaded()

func test_scripts_loaded() -> void:
	print("📋 Test 1: Checking if all scripts are loaded...")
	
	# Try to load each class
	var octree_script = load("res://src/voxel/octree.gd")
	var chunk_script = load("res://src/voxel/voxel_chunk.gd")
	var world_script = load("res://src/voxel/voxel_world.gd")
	var marching_script = load("res://src/rendering/marching_cubes.gd")
	
	var all_loaded = (octree_script != null and chunk_script != null and 
	                   world_script != null and marching_script != null)
	
	if all_loaded:
		print("   ✅ All scripts loaded successfully\n")
		diagnostics["scripts_loaded"] = true
	else:
		print("   ❌ Some scripts failed to load")
		if octree_script == null: print("      - octree.gd failed")
		if chunk_script == null: print("      - voxel_chunk.gd failed")
		if world_script == null: print("      - voxel_world.gd failed")
		if marching_script == null: print("      - marching_cubes.gd failed")
		print()
	
	print_diagnostic_report()

func print_diagnostic_report() -> void:
	var sep = ""
	for _i in range(60):
		sep += "="
	
	print(sep)
	print("� DIAGNOSTIC REPORT")
	print(sep + "\n")
	
	var all_passed = true
	for test_name in diagnostics.keys():
		var status = "✅" if diagnostics[test_name] else "❌"
		var result = "PASS" if diagnostics[test_name] else "FAIL"
		print(status + " " + test_name + ": " + result)
		if not diagnostics[test_name]:
			all_passed = false
	
	print("\n" + sep)
	
	if all_passed:
		print("🎉 ALL TESTS PASSED - Engine is ready for use!")
		print(sep + "\n")
		print("Next steps:")
		print("1. Read QUICK_START.md for basic usage")
		print("2. Check DestructionController for example code")
		print("3. Modify destruction_controller.gd for your game")
	else:
		print("⚠️  SOME TESTS FAILED - See errors above")
		print(sep + "\n")
		print("Troubleshooting:")
		print("1. Check console for detailed error messages")
		print("2. Verify all scripts exist in src/voxel/ and src/rendering/")
		print("3. Check Godot version (must be 4.6+)")
		print("4. Clear .godot/ cache and reimport all scripts")
	
	print("\n" + sep)
	print("Diagnostics complete!")
	print(sep + "\n")
