class_name MissingTexture
extends RefCounted
## (build 97) MISSING TEXTURE: the picture that shows wherever a texture isn't
## there (its file is gone, or broken). It's written into the game's own code,
## right here, and isn't a file among the textures: whoever edits or removes
## those can't take this one away with them.

const PNG := (
	"iVBORw0KGgoAAAANSUhEUgAAAM4AAAAyCAAAAAAxJLt6AAADcElEQVR42u2YoW9kNxCHPxd6b/+ARDqvgk4KOenSk8q8IKSkJcGOerTlB04q9qKStrynVqqq"
	+ "IC84UtDDcWikoFMCvKTM26VTYPvtS5Rs2mOtbBC92GN7vpn5jaMo4f80PqHjdJyO03E6TsfpOB2n43ScjtNx/hHOeq7UKbCaKbWAUzVbcTFRSs3XAJwqpdQS"
	+ "4GKiFizLLxeTyUXdpCYX7aylamO5ntev09VMndbFyXdbAxZqtipHLIaNy3amUkotHvBYdo1kwImIBx0lW5z4ss2ksgrgRSSgo7hiHTBJxNULXD3LtxtNipq2"
	+ "00MQiRqTRgbiyraoCcNBBJEw+r5v7MYJ+ilOJBn91CSJGp8MTiRqnIhHRxFXf5qULego4nEirmC68c3ZYnNjHwJmczJ1ohkkgy8hMClbXFnyZWKXw7uL7ZIX"
	+ "AG9vXqmDKWmjj4ETOPqW6zXw8hl4s0msr5nvXZ3D5ne45JDlW8Jr4AfL2XBc/sDnT4AzXj6rU3vf8/7nz2749WhsEG/0cbn/YHp1zmHzZv2O+d5Oj3dmx5lv"
	+ "sDkZ/QYv4rA52xJ1EZHAEKuoCRKwBpOS0VFcCfOdZJdU1XgPGdvWTjVoSUgG31LpIQxZe3DsxMnW/oLNHucI1YuoobnqBk+qdLyDELVJydxX3dXLkXQKwuBj"
	+ "NWi8gbF0bH5UOruL7ep8NoXVj/qra73P1TkncPRXgPfTBcBP2cIXs1Upn/W1Pj6Bs7SZ76U/9T4sho5U+uQ7DqZA2tSJQ4AzsF/fNsgfytIl5tP1dWP/4wmX"
	+ "9Vvvf0yxBXzU9g0uaptHAk5mq0gPvoQzapOyRX+Jl6hLf4Ct6odSuVWIfhTsZlBvyhaboy7n+7tV+u+LzROiBh1D6VU212oI6FjvriRFOll8ARiKzY9cv086"
	+ "AZ4/b8G5I52oB+mU8Dwqnd04Tsfy8riWgdDar83ZYtLQBHQsb0Uy1FdHR7njwNbLIONuEpp4WhsuWKUGHCa1EIwa/EfgZGtSMuiYrY7Fi9KHbj9pNje8UNqD"
	+ "k+0TO3JgJPDRe1qe51sdYHzLdpOO25f4nq75OE7UNg+qaKEJ7W+CdqsfCq6t+23bG0dzK53m1G8MZ7rbqfTN6ajLXDK4gfJhBan+P+qO03E6TsfpOB2n43Sc"
	+ "jtNxOk7H6Tgdp+N0nP/I+BtMOjRKCo/hPAAAAABJRU5ErkJggg==")

static var _wide: ImageTexture
static var _tile: ImageTexture
static var _layers: Texture2DArray
static var _flat: ImageTexture
## which ones were missing (each is said once in the console)
static var gone := {}
## (tests, pictures) files to pretend aren't there
static var pretend: Array = []
## The copy with no textures at all (export feature "notextures"): none of the
## files are in it, and ShroomCraft's blocks do without their pictures too.
static var none: bool = OS.has_feature("notextures") or "--notextures" in OS.get_cmdline_user_args()


## The picture itself.
static func picture() -> Image:
	var im := Image.new()
	im.load_png_from_buffer(Marshalls.base64_to_raw(PNG))
	im.convert(Image.FORMAT_RGB8)
	return im


## For something as wide as the picture (a sign, a logo).
static func wide() -> ImageTexture:
	if _wide == null:
		var im := picture()
		im.generate_mipmaps()
		_wide = ImageTexture.create_from_image(im)
	return _wide


## For everything else: four times under each other, so it's square and can
## still be read on a wall or a block.
static func square() -> Image:
	var one := picture()
	var w := one.get_width()
	var im := Image.create(w, w, false, Image.FORMAT_RGB8)
	im.fill(Color.WHITE)
	for i in range(4):
		im.blit_rect(one, Rect2i(0, 0, w, one.get_height()), Vector2i(0, int((i + 0.5) * w / 4.0) - one.get_height() / 2))
	im.resize(256, 256, Image.INTERPOLATE_LANCZOS)
	im.generate_mipmaps()
	return im


static func tile() -> ImageTexture:
	if _tile == null:
		_tile = ImageTexture.create_from_image(square())
	return _tile


static func _load(path: String) -> Resource:
	var r: Resource = load(path) if not none and ResourceLoader.exists(path) and not path.get_file().get_basename() in pretend else null
	if r == null and not gone.has(path):
		gone[path] = true
		print("Missing texture: " + path.get_file())
	return r


## A texture from its file, or MISSING TEXTURE.
static func of(path: String, is_wide := false) -> Texture2D:
	var t := _load(path) as Texture2D
	if t != null:
		return t
	return wide() if is_wide else tile()


## The same for several in one (the SteamVR copy's map textures).
static func layers_of(path: String) -> TextureLayered:
	var t := _load(path) as TextureLayered
	if t != null:
		return t
	if _layers == null:
		_layers = Texture2DArray.new()
		_layers.create_from_images([square()])
	return _layers


## One that isn't a picture but says how bumpy something is: flat, if it's
## missing (its picture beside it says so).
static func bumps_of(path: String) -> Texture2D:
	var t := _load(path) as Texture2D
	if t != null:
		return t
	if _flat == null:
		var im := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		im.fill(Color(0.5, 0.5, 1.0, 0.8))
		_flat = ImageTexture.create_from_image(im)
	return _flat
