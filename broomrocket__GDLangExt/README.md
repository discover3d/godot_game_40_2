# GDScript language extensions

This repository contains a number of quality-of-life improvements for GDScript.

## Installation

Download this repository as a ZIP and unpack it into the `addons` folder of your project.
You can (but don't have to) active the plugin.

## Error handling

The `Error` class provides an error container with a code and a message. Using it is simple:
	
```gdscript
func my_function() -> Error:
	return Error.new(
		ERR_INVALID_DATA,
		"The data you provided is invalid."
	)
```

You can also return `null` to indicate that no error happened.

## Error returns

When you need to return a value along with an error code, you can also use the `ErrorReturn` class:
	
```gdscript
func my_function() -> ErrorReturm:
	return ErrorReturn.new(
		"This is a return value",
		null
	)

func my_erroring_function() -> ErrorReturn:
	return ErrorReturn.new(
		null,
		Error.new(
			ERR_INVALID_DATA,
			"The data you provided is invalid."
		)
	)
```

You can then access the values like this:

```gdscript
var data = my_function()
if !data.is_ok():
	print(data.error)
else:
	print(data.value)
```

## License

This project is licensed under the MIT license. Please credit us in your game credits as "Broomrocket".
