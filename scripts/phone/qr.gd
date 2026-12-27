extends RefCounted
## Draws a QR code for a short text, such as the address phones open to join.
## Byte mode, error correction M, versions 1 to 3 (up to 42 bytes): all an
## address on a home network needs, and each fits in one block of codewords.

const DATA := [16, 28, 44] # data codewords by version
const ECC := [10, 16, 26] # error correction codewords by version


## The code as rows of modules, 1 for dark, without the quiet zone around it.
## Empty if the text is too long.
static func matrix(text: String) -> Array:
	var bytes := text.to_utf8_buffer()
	var v := 0
	while v < 3 and bytes.size() + 2 > DATA[v]:
		v += 1
	if v == 3:
		return []
	var words := _codewords(bytes, DATA[v], ECC[v])
	var n := 21 + 4 * v
	var best := []
	var best_score := 1 << 30
	for mask in 8:
		var m := _place(n, v, words, mask)
		var s := _penalty(m)
		if s < best_score:
			best_score = s
			best = m
	return best


## The code as a texture, black on white, `scale` pixels to a module, with the
## four blank modules around it that readers need.
static func texture(text: String, scale: int = 8) -> ImageTexture:
	var m := matrix(text)
	var n := m.size() + 8
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	img.fill(Color.WHITE)
	for y in m.size():
		for x in m.size():
			if m[y][x] == 1:
				img.set_pixel(x + 4, y + 4, Color.BLACK)
	img.resize(n * scale, n * scale, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)


static func _codewords(bytes: PackedByteArray, data: int, ecc: int) -> PackedByteArray:
	# 4 bits of mode (0100, bytes), 8 of length, the bytes, then 4 zeros.
	var w := PackedByteArray()
	var carry := 4
	for b: int in [bytes.size()] + Array(bytes):
		w.append(carry << 4 | b >> 4)
		carry = b & 15
	w.append(carry << 4)
	var pad := 0xec
	while w.size() < data:
		w.append(pad)
		pad = 0xec ^ 0x11 ^ pad
	# Reed-Solomon: the remainder of the data over the generator polynomial.
	var gen := [1]
	var root := 1
	for i in ecc:
		var next := gen + [0]
		for k in gen.size():
			next[k + 1] ^= _mul(gen[k], root)
		gen = next
		root = _mul(root, 2)
	var rem := []
	rem.resize(ecc)
	rem.fill(0)
	for b in w:
		var lead: int = b ^ rem.pop_front()
		rem.append(0)
		for k in ecc:
			rem[k] ^= _mul(gen[k + 1], lead)
	w.append_array(PackedByteArray(rem))
	return w


## Multiply in the QR code's GF(256).
static func _mul(a: int, b: int) -> int:
	var out := 0
	while b > 0:
		if b & 1:
			out ^= a
		a = a << 1 ^ (0x11d if a & 0x80 else 0)
		b >>= 1
	return out


static func _place(n: int, v: int, words: PackedByteArray, mask: int) -> Array:
	var m := []
	for y in n:
		var row := []
		row.resize(n)
		row.fill(-1) # not placed yet
		m.append(row)
	# Finder patterns in three corners, with a light border.
	for c: Array in [[0, 0], [n - 7, 0], [0, n - 7]]:
		for dy in range(-1, 8):
			for dx in range(-1, 8):
				var x: int = c[0] + dx
				var y: int = c[1] + dy
				if x >= 0 and y >= 0 and x < n and y < n:
					var ring := maxi(absi(dx - 3), absi(dy - 3))
					m[y][x] = 1 if ring in [0, 1, 3] else 0
	if v > 0: # the alignment pattern
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				m[n - 7 + dy][n - 7 + dx] = 0 if maxi(absi(dx), absi(dy)) == 1 else 1
	for i in range(8, n - 8): # timing
		m[6][i] = 1 - i % 2
		m[i][6] = 1 - i % 2
	# Format: error correction M (00) and the mask, with their own check bits.
	var rem := mask << 10
	for i in range(4, -1, -1):
		if rem >> (i + 10) & 1:
			rem ^= 0x537 << i
	var f := (mask << 10 | rem) ^ 0x5412
	for i in 15:
		var bit := f >> i & 1
		m[i if i < 6 else (i + 1 if i < 8 else n - 15 + i)][8] = bit
		m[8][n - 1 - i if i < 8 else (7 if i == 8 else 14 - i)] = bit
	m[n - 8][8] = 1
	# The codewords, in pairs of columns from the right, up then down.
	var k := 0
	var up := true
	var right := n - 1
	while right > 0:
		if right == 6:
			right = 5
		for step in n:
			var y := n - 1 - step if up else step
			for x: int in [right, right - 1]:
				if m[y][x] != -1:
					continue
				var bit := 0
				if k < words.size() * 8:
					bit = words[k >> 3] >> (7 - k % 8) & 1
				k += 1
				m[y][x] = bit ^ int(_masked(mask, x, y))
		up = not up
		right -= 2
	return m


static func _masked(mask: int, x: int, y: int) -> bool:
	match mask:
		0: return (x + y) % 2 == 0
		1: return y % 2 == 0
		2: return x % 3 == 0
		3: return (x + y) % 3 == 0
		4: return (y / 2 + x / 3) % 2 == 0
		5: return x * y % 2 + x * y % 3 == 0
		6: return (x * y % 2 + x * y % 3) % 2 == 0
	return ((x + y) % 2 + x * y % 3) % 2 == 0


## How hard this mask is to read: long runs, solid blocks, and an uneven mix of
## dark and light. (Any mask is valid; this only picks a good one.)
static func _penalty(m: Array) -> int:
	var n := m.size()
	var score := 0
	var dark := 0
	for a in n:
		for flip in 2:
			var run := 0
			var last := -1
			for b in n:
				var c: int = m[b][a] if flip else m[a][b]
				run = run + 1 if c == last else 1
				last = c
				score += 3 if run == 5 else (1 if run > 5 else 0)
		for b in n:
			dark += m[a][b]
			if a > 0 and b > 0 and m[a][b] == m[a - 1][b] and m[a][b] == m[a][b - 1] and m[a][b] == m[a - 1][b - 1]:
				score += 3
	return score + absi(dark * 20 / (n * n) - 10) * 10
