extends RefCounted

## One cloud transaction per completed input. Device preferences and the previous
## known-good file stay on this computer. Never deserialize objects from disk.
# Older clients must see a newer format and stop before trying a stale
# backup. Their old story validator would otherwise discard the new flags.
const VERSION: int = 11
const SLOT_COUNT: int = 3
const MAX_MOVES := 16384
const SLOT_KEYS: Array[String] = ["level", "record", "retired", "session", "started", "progression_version", "passage", "seen", "reopen"]
const SINGLE_CAMPAIGN_FORMAT := 4
const MULTI_CAMPAIGN_FORMAT := 5
# Only listed past layouts may resume with a partial replay, and only on
# their specified target layout. Keys are zero-based IDs in the 100-puzzle edition.
const CHECKPOINT_UPGRADES := {
	0: { # Pump Restart. The right-hand stop prevents a third push.
		"old": ["87aa0b009bc187bb23c4bae9642cf7c7f20be35ecb1cbe2c42742a2505ab262f"],
		"current": "fdb511ec50f425f6197daec00b337bc0549916ec1fdc14e94ffdd98d19cc0048"
	},
	2: { # Orbital Shift
		"old": [
			"00731a5e92a3620b3c0fc0d244e011b73692173d366a947ea75dcec96bf1f08b",
			"66f6daaa2ca336475859886dc4273776a8ebb3ead882c3b26fa4044750a3aff9",
			"4921f9433146ae209542481fb0e90fe881a05798ff7b4134e696e0a9122fb26d"
		],
		"current": "8552dbc60f2b818cbedc10d34d1a3b9ea358be0d43b99b5fac07ccbdd77bc45d"
	},
	3: { # One Step Down
		"old": [
			"729a8a301084a52bca0c2f07bf23990778ca115316a67fe85a3f99dd3ef1fe46",
			"70a33c45e3cc632b5e4ed9afc6be01ca1ca8f3c7f7e10456182e4e9e104ec35f",
			"ee4aafd72a57fc860e0326754c615d8e84829b09d440e8c9ebdfb7ec63d6fc36"
		],
		"current": "ec3b8adb8624de49beef2af8fde7dcf405310c68bcd6e8bbcea88c91b282b9ed"
	},
	4: { # Shadows Meet
		"old": [
			"fe0525c7472e49c121a98385593bfd2332015835cdc195fe2f1332a15c522755",
			"45af06e6d012dd65249eb9cf22cfb837a8c448041ea5c860ab732f01ac97725e",
			"7468d6b0ae51dec62569f15567d9665ad0bc78257753267e33da84c362585fb9",
			"d7984b01dbce420e697df1919b4878b89437b66f21e6855efc96802469b8d777",
			"a9941abb925676fe095566094d7a9f840d33df2071a1599d5132448d8b92e5ea"
		],
		"current": "435707c252ebb50e29e9977d63c1075da6bcd966a760934e9842fcf20926415e"
	},
	11: { # Chasing Light
		"old": [
			"1e3828200acbba9375c9a42d63331a587a3172dcd762e1acebb34833f5f4bbde",
			"f9bc2e5e844c47eeae57bbf00136b7e54e0bf7505c5894a6df238dfe11cce4ff"
		],
		"current": "6a9f1cecb789b0a40527a5b96234189283326a609728847543b1ae3e02a94d80"
	},
	14: { # Rain Catcher
		"old": ["163b5cfcac882566fa195be5e21c5ae369e707e04c874291d359069c0f89b925"],
		"current": "e535adc0d756ff3288d8aff6f8909cd7be55c4a4f7b1c603cdaa32764ddb6b50"
	},
	15: { # Ridge Lanterns
		"old": [
			"50618799d1901ad8f981519c55ac74c50ef987aee415866a6c13a1cd55346575",
			"0b79332f1cc566ba066637a3a8860366d6306b2601a0b2a4ff73e60eb85b6bb9"
		],
		"current": "78a178054ad3b79d7848aeea681242242ab3bb1bcdae37826bab025440a37266"
	},
	20: { # Tide Gate
		"old": [
			"5f906c5de1675dc9b70e8ec15f66d445ac05cdfed79f6cfd1acc7473f9c46451",
			"5f1d9e21d2d490a4205ae8d33657ed1bf0642ee94db789af0b2f1ec6bfdc6b20",
			"400241b2e5b7409666304c9e22314f055e67a69b81c10aac2dfd167a9b101e7e"
		],
		"current": "79d66fb7b059a5b75188bd7882fa55ffd352755ebb4f905e53d7bdbee40cfd4c"
	},
	22: { # The Last Petal
		"old": ["cbce51383b9e38186e669c0866bc16c67c1e3131c1c2b694221f859ab63ed601"],
		"current": "ee12efe9f3f8aa211974b4543fc5b837d393619f7f9ca65eed31b88be671e430"
	},
	23: { # Open Space
		"old": ["e753baf432d72dbe83e6301489d4baecda103e5ef1b1e6c6770caf1920cd0b41"],
		"current": "d21fe587c9dddf417fea49046612f198d2d10ea86b426d5e20a8fe7b59b2788f"
	},
	30: { # A Light Within
		"old": ["e78437f438851a9acf98b041ed59a0376d30c5007e2401a0015f8a451d77cea8"],
		"current": "a2fb4446eb2d99b74b8e9455a5f619ddf31a1c52790aed5873b7b11c3cf967ad"
	},
	40: { # A Moving Window
		"old": ["c191f35aa0af506e68ca0f988d8d080a27eb8dd9b323ec8821089dcaa77bef0f"],
		"current": "f2cd25fc9d934cdc57aa791e2104b9753f4c8b9dcaeedb07071d0f310365cd47"
	},
	32: { # Rain Within
		"old": ["bb3bcdf770189627c0cd46ef5222f17ca725e2cdbcc1cef37ffab8303e6cba46"],
		"current": "9a01405e08389bb0428a47b5502201505d41dc66dbb4e9d8b0fd7af8e15ec1de"
	},
	41: { # Light Across the Gap
		"old": [
			"1f8dbfbe7ce6c305d7ecb0f6878d73581e40f8180d4f543ffbcf1603a7a48d99",
			"e28e8c5391113f3ed4da7693e449b97f0ce94429eeca9c72da9659b4b2010314"
		],
		"current": "e791bbf4d080718606df0690b9fa16ec49271e005202ccbc2311c30266db3418"
	},
	45: { # Broadside
		"old": [
			"bd4e020475cbdf0bad4d009af8aa75b59b5334cca42b52b9b73b0f624c9d109f",
			"94e25716c0071f10c9667d91ccbb5b1483923d2edcd563ed229c93071ede92b7"
		],
		"current": "e62cec0f0178ada35fd985192dea4889b9ef9f836ba83820f510903a20ef6548"
	},
	37: { # Beyond the Eaves
		"old": [
			"a1f2699577760f44886fbcd0373c4d40c0296d5016dfe78663a738e972be3951",
			"fc6b3f7710ea40132d58f1438d2194dbd465dc8ddb6c14b208a9446c32f9f3fd"
		],
		"current": "72319bda098dd07a7764bd53496a0efd8f24b4d4ef5cf3d68b8ab7db61f57b19"
	},
	39: { # The Empty Shore
		"old": ["1a536b4fa8ce6c9f188a31d8ca3d00c0f772c43269276f3b385916d743f06918"],
		"current": "41c9a030e529b4a053ba9e9c1c80c14c9596136e7453999419f5ca2655da0caa"
	},
	55: { # Twice in One Pool
		"old": [
			"e89086967ae1197750e592783352022970cebdc8d1b77c3eb26f71b74b01c9c3",
			"6a7408959334eeac94de5e4f68ab708d046c8d1d1c4cbf8e190991f7eeec918b",
			"2d46b4bd5bb988842f38785d289a2887500b8c4a8329a745f2aea1553c81a486"
		],
		"current": "bbca2c797650115c5cf87622f0bd299d12aa80ffa337ce9d914e41449c73db3d",
		"first_moves": {"U": "R", "L": "D", "R": "DRR"}
	},
	61: { # One Step Farther
		"old": ["9525649d0b00d46c06412e846a139f5a6d9f2344810f66ab366e48a01eccbeb5"],
		"current": "4e7cc59ca4e68e392c5a439cb54e82abe45dd96908a0759a1b22fe424cd7a9a6"
	},
	68: { # An Icy Landing
		"old": ["3d4309c82b69e363c6cd0e5dff9b9bf171449d8637369d1f18e2e7daefeeb03d"],
		"current": "428e2152d7e85066ad0e101dc29abb0beb7e22536acd4b6651808a150362626c"
	},
	79: { # The Last Crossing
		"old": ["838517328cb0258e1398034a9711a4cbce95f54737a8f48e101b1a9cecc4b003"],
		"current": "8a878c88e08704c78812532bef3a1d7a622cb50c5075905fbdf37ea1f4957611"
	},
	81: { # A Crack of Light
		"old": ["65067e9875bb75a7d14897196b3f25c1782437753c6eefdc973db142f7a4f644"],
		"current": "04b821def9165ad6e1f80d621fd278ce3958ae015e803eee0456ddeae044f4f0"
	},
	82: { # Over the Ridge
		"old": ["73ca7ec4f5f8b454bbe8e9db1203ca89d9504f35ceb6dc0a61ad41c684e35078"],
		"current": "28513ccd3c34f6e0b748052b2d0b94abe3baf5df826376177e2915b34fb456e3"
	},
	85: { # Frozen Fuse
		"old": ["cce3ef2dfa89cd76e1c98e73d847e9229bdd4e98d9abdda23a9147826560eb70"],
		"current": "842503b65a6f8c2f9406116851a360d9e8abbf95c00f218b3a5c75d1d98e948c"
	},
	86: { # Over the Wall
		"old": ["86650a665be4e411ff5103fdb8b14792a93fbc8b3ffa4b220cf695c49f70c385"],
		"current": "351505a65e54c9c0b133e25548d80f1bd255131456ded7e947475949644e38ad"
	},
	87: { # Double Duty
		"old": ["5ff6fc46459bde7cd0e7fc8cda42c053613d0eb802385a3801bb50c3ef1de532"],
		"current": "4b4936d2807a80441fd7deccddfda10a20114e7f0bd9ae375b0298a66f1feeb9",
		"flip_rows": true
	},
	88: { # Falling Star
		"old": [
			"31f9efe03ca5e849b313d508fbdbb54d21fddda2a5e5cfb22ecc4e9e6e39b8bb",
			"e0bdc010cd9f9a5e54d240edc04540e56bbaadac52676602de0b7ebb3cb6723b"
		],
		"current": "9fa4e6bc4eeac372c8ea17410a88b083da50d907da1f593a5fc13244baad5aee",
		"rotation": -1
	},
	33: { # Half a Sky
		"old": ["1e7a63b9bc14e7410fb6889399b4138bfb2536666390fc24abff133a2c2bd6fc",
				"5cb6189ebfeb002d174b1e3d28b595ee30b827d77ddf6b5452c74fcb7e00cd35"],
		"current": "358183c9a589b24b3d9382d64bd0b0d49830322fa6aa6524c8ab2e54277eeb9c"
	},
	34: { # A Hold Full of Moonlight
		"old": ["e10ba1083f865bf60d64b7105d2de54ecb25e1f06e6ec7621fa88e47b6f2975a"],
		"current": "a306c453ec9c75241cc32064828c4a71d09fdb379d996da23adc02d5b46ffc0e"
	},
	26: { # Northern Lights
		"old": ["efb2d7809754b0ef21688aff2f8998274c38d4cb4d2e2b4b66a49727c3d67cf8"],
		"current": "eb1ea456c91db5b04b1421f628317346617c4fbaf78496f5f1e52101e541d671"
	},
	27: { # Three Passengers
		"old": ["2e1f751ffe5aa1edc1306bf240ab92960dbebfc68bb6494d998a8e16071b98aa"],
		"current": "368d80faddee4fa87e2a8f66e2d4e7e120f231c4fc5bfca2864885ba129b6f9a"
	},
	47: { # Hold the Shade
		"old": [
			"cb94a8c7d88616b2c018bf28ec0546367301a96cbdad21873a5f50d7f2dde05d",
			"e43f633ecfb756f73bc3e2f97a24a8e0b1acdb65d79bbc49eaf6d4f6357cfeb4"
		],
		"current": "05810dc7be4cb7026b7f30ecc46d76c8b42a44b3b55fa0af58ac7448ba4dc13f",
		"rotation": 1
	},
	76: { # Catch a Drop
		"old": ["d9f0a8c403c1149f9447760661ff2f263a81a827885ff02d4a791c74bec8634b"],
		"current": "00c279da615e20a44e82d4182e80a6ba68c8c0d920e8e9b19ae5cb642c0c9f80"
	},
	49: { # A Light Across the Water
		"old": [
			"14790918c3df9a8ae2e39958cec2d03b97090ddfebda4bd7120b63b0a661aa18",
			"4a8b08f9bff3b285d3500e8551fbb958fd8cb392408a70a66727fd5983b278d3"
		],
		"current": "19e1bd9308276df48747bf5abc1243a7ce03a64bc214f76062afe470491cc314"
	},
	50: { # A Drop Left Behind
		"old": ["9fe016222f334ee7ad27eb5a88b1d27e2b2c4526e41c80cf23ca878ef1553e17"],
		"current": "db223ba38053890bd88705e2704ed579a0b1d4c6c3ee82bfdc3780078ef73fc7"
	},
	57: { # Three Tides
		"old": ["924437b29fcbb1f189909f6fc21ab23a5bee29cb136d726dc7f5818a4a2c9022"],
		"current": "46bfebea51f3866253a6687886333de9a22aa4f85d11639988edd0f59f02521e"
	},
	# 58 now has a different layout. Keep its lamp and position,
	# but never replay a Parting Tides walk on the new echo board.
	59: { # Two Tides
		"old": ["88ec388a5b808e78a8cc0413f80be3d873b60edd020f9c681fdf0ba708426455"],
		"current": "c7056a2c64796920faeb20579ffdb56350542b6e6484df73d377013b33c1b4f7"
	},
	67: { # Stay Aboard
		"old": ["ad264339568ef7bd59211fbf9ec5d2065deadf1a39547c81f0e00ba30849a40e"],
		"current": "f17d2fa750e14235a7cf30a22b65bfb02f9f89816137fd211bd8000237fccf31"
	},
	90: { # A Moonlit Stop
		"old": ["fe7facd9997dcdc8aa2274939d01c7a41d299165b3c485927fbb5fbce280af9d"],
		"current": "6eff86843dadfeb09f2d3b4c34465481b39ea5d5626677eddcdd79b2e76b3ced"
	},
	92: { # Offset Ice
		"old": ["13649c4c1702c17c9f8adb304bb6466eca04e2d0cd3b1480a85f88cee830007d"],
		"current": "ce231cfaedeeaf41b997a47c493f3d090c2fed0bf689bdca0e91515318feab89"
	}
}
# 1.6.4 keeps the old slot and lamp for every redesigned puzzle. Only
# these boards still share a playable route. Map an older orientation
# first, then join the previous path if the cat's start moved.
const SURFACE_UPGRADES := {
	15: { # Parallel Circuits inherited the Chasing Light board, not the old Ridge Lanterns route.
		"from": CHECKPOINT_UPGRADES[11].current,
		"current": "0493d00afa30cbf70376a4e7c6805d4df5430e8916e09e148c7c2fa9907d8e25"
	},
	17: { # Return Line. Both earlier sets of stairs lead onto the new west platform.
		"from": "881d52e47da7c70ca85be4427e4162eb21058c0b627ef11dcbfeecf9a564c2d8",
		"alternate": "8a0bdd4ac7c37f903d89563a0d9c3c1d07f051debae3e463c2141a3f1f2aa1ce",
		"current": "62c24df6275129e4ddf273182cb44509f3a0a6f8efac8f1aa523615ec7ce533b"
	},
	18: { # Last Delivery. Keep the longer walk around the lower flame valid.
		"from": "ff21951104ff1fd929be00244ca7e7e8156d7aa3ee489172a6a1c2269b165d8f",
		"current": "3ac9bc9b143c8a62aaacee41d551a40df5d2f90546fc18a52abcdc61b2aac351"
	},
	50: { # Light Cache. Walk back to the east bank without moving the crystal.
		"from": CHECKPOINT_UPGRADES[50].current,
		"current": "5e9ff341fc329afe92f19a09997bcf8602845c26d08e6a2b10b248582094294c",
		"approach": "RRD"
	},
	55: { # Read Only. Rejoin the previous start below the ice.
		"from": CHECKPOINT_UPGRADES[55].current,
		"current": "a588d313f1ed6ca23b4a232e13b6cd0014875f2ae65e5d0088eb770f9c842ea2",
		"approach": "LLLD"
	},
	54: { # Exit Trace. The new rim lets the cat circle back through the rings.
		"from": "59842cb64f00d54f99f720b0fe403393db1536e12a2110c6d11937a1038ba280",
		"current": "6867c94d662ad7cbdcafcdaca63839fd490c99c15b45af7a2129bcf3443cb413"
	},
	20: { # Violet Express. The far ring stands above one connected fire.
		"from": CHECKPOINT_UPGRADES[20].current,
		"current": "dc0a1c5a975fb888e6136a1c3993f87efa0db3783e3a389a493f1c16ba0f436e"
	},
	3: { # Pressure Drop. Keep both the original shelf and the previous east bank.
		"from": CHECKPOINT_UPGRADES[3].current,
		"alternate": "0457e44baad1489985892753aa5d4695292a6bd64b2f098ef8351d0f224de701",
		"current": "3db866aaa93f81993df49f851d5d99cac6563757d8af8f69a20930cf0a462b5a"
	},
	12: { # Reverse Feed. Rejoin the previous path from the south.
		"from": "1af37510ceaa97ac2ee214d2dbb802dc6687d026bea09fb73a56b6f3da9a9eeb",
		"current": "c50353e6293b77d3337099cb30f768d2af91fbf50a776851b6de9bce7b07cdf3",
		"first_moves": {"R": "ULL", "U": "ULLLU", "L": "ULLLL", "D": "LLL"}
	},
	30: { # Folded Block
		"from": CHECKPOINT_UPGRADES[30].current,
		"current": "c73d3ebc81461f7ef564a66604b4b5f8ca174676322fc140b2dff37b13393541"
	},
	7: { # Uplink
		"from": "2d7812e41c016606fd3962775e5877ba9c0bfa55ad2d3b32817357f6f24b160c",
		"current": "f500ea917629bd7faa905dc806194fbdd29505a3cf58fb59dd65968e73dbe11c"
	},
	47: { # Delayed Ignition
		"from": CHECKPOINT_UPGRADES[47].current,
		"current": "97ecfb6d657933fde57b5f4a71d50e36a8fa38932490542f310f53b4baa93904"
	},
	44: { # Pod Transfer
		"from": "772c7f9c7bc98743e327c9a8611b46c44217e79fc5899879d7b15670c925bef7",
		"current": "cc7b8699287404105237461cd11287b7cfdd6b6e760f0dd54447f6d34488f0b6"
	},
	48: { # District Relay
		"from": "0f80041a34df181596fc42299b897273032a6e553ae49686c34e05c8ea151926",
		"current": "1dbfb7db611f026b314354037e68abe5b7afaad14b28c1c1805cb8af4d5bf3ff"
	},
	60: { # Light Shuttle
		"from": "e0bbf61adc149269d0facf57d57882cd4dd4864662fb575dcc5419945aefe0d9",
		"current": "2c0199130d23d826263e4bf22f239f3db9e63260e4d3403dd1940ab51b4b289a"
	},
	61: { # Back Dock
		"from": "1f1608cb34351ce3e519d65db9b54ab3d6f726125aee89f7a0c356c823fec8f6",
		"current": "728bf250b235535fee1ee5fd9d89a4f873c7ad2f5c1d57170c86ede46b0874e5",
		"first_moves": {"L": "DL", "R": "DR", "U": "", "D": "DD"}
	},
	65: { # Loop Junction
		"from": "2370877fde2890ff1173327be44347fd66666eeb17d20526614f02865c6da34a",
		"current": "ccf184c51466b660b2199c14f8ac0d06c40c45c055d2342caa4b12e53753b11e",
		"first_moves": {"R": "", "D": "LD", "U": "LU"}
	},
	63: { # Round Trip
		"from": "ea49c4d97ab268becf484eee52a683c3c24664ff0093fd2e85e7984e9ed6e349",
		"current": "dfb331161f228cdc1162c55e18993a9614c55459eab5892a9bbe41ec31a91d87"
	},
	67: { # Sky Platform
		"from": CHECKPOINT_UPGRADES[67].current,
		"current": "21f8d650606590c67a2d0877a1f55fea29c47aef54974991707348fe56960a86",
		"first_moves": {"U": "UUR", "L": "U"}
	},
	68: { # Port Busy
		"from": "70e49dd7f66930c1d2f2333a5bd50d96ab59aff6a190bcf9ba5cb2a6aa11019e",
		"current": "6c212a0ecc85bcbc87a77aed60df1af274331934dc3d050a73c47b8c5170063f",
		"first_moves": {"L": "UL", "R": "UR", "D": ""}
	},
	69: { # Outer Loop
		"from": "ddc0b394b577ad7347322dcbeb147964e6dc95922ea22fcc5170ee5971f1f200",
		"current": "53013b9dfe5d209dbd5e7054fa9bdc7d985a97485e9ff58e26d27711f5dd6d2c",
		"first_moves": {"U": "LU", "D": "LD", "R": ""}
	},
	79: { # Manual Switch
		"from": CHECKPOINT_UPGRADES[79].current,
		"current": "49dbf134d3555eabe2daa76826ad024255601b84ab2664f6dcea81ff8d3e9d7c"
	},

}
const SETTINGS_FORMAT := 4
const LANGUAGE_NAMES := {
	"zh": "简体中文", "zh_TW": "繁體中文", "en": "English",
	"ja": "日本語", "ko": "한국어", "fr": "Français",
	"de": "Deutsch", "es": "Español", "it": "Italiano",
	"pt_BR": "Português (Brasil)", "pl": "Polski", "ru": "Русский"
}
const PROGRESSION_VERSION := 8
const PROGRESSION_BY_FORMAT := {4: 3, 5: 3, 6: 4, 7: 5, 8: 6, 9: 7, 10: 8, VERSION: PROGRESSION_VERSION}
# The ten passage bits never change. Story bits 1–8 belong to the old
# interludes. Preserve them and give the new nine landfalls their own range.
const ISLAND_AND_FINALE_MASK := (1 << 10) - 1
const LANDFALL_SHIFT := 10
const STORY_MASK := (1 << (LANDFALL_SHIFT + 9)) - 1
const OLDEST_FORMAT := 2
const PROGRESS: String = "shadow_flows_save.json"
const SETTINGS: String = "settings.json"
const LOCAL_KEYS: Array[String] = [
	"lang", "master_vol", "bgm_vol", "sfx_vol", "bgm_enabled", "sfx_enabled",
	"ambient", "reduced", "anim_speed", "graphics_high"
]
var directory: String = "user://"
var recovered: bool = false
var blocked: Dictionary = {}
var active_slot: int = 0
var _other_slots: Dictionary = {}
# A stale window must not roll back all three slots when it next autosaves or quits.
var _observed: Dictionary = {}


func select_account(account: int) -> void:
	directory = "user://profiles/%d" % account if account > 0 else "user://"
	active_slot = 0
	_other_slots = {}
	_observed.clear()
	blocked.clear()
	recovered = false


func demo_directory(account: int) -> String:
	# The old demo used a sibling of the retail user directory. Match
	# the selected profile exactly. Never search another SteamID or use the
	# shared offline save as a fallback for an authenticated account.
	var relative := "profiles/%d" % account if account > 0 else ""
	if account < 0 or directory != "user://" + relative:
		return ""
	var base := OS.get_user_data_dir().trim_suffix("/") + " Demo"
	return base.path_join(relative) if account > 0 else base


func has_progress_file() -> bool:
	var path := directory.path_join(PROGRESS)
	for suffix: String in ["", ".bak", ".tmp", ".old"]:
		if FileAccess.file_exists(path + suffix):
			return true
	return false


func seed_demo_progress(data: Dictionary) -> bool:
	# Keep the original demo read-only. Publish all three slots together,
	# and only if retail has no save or recovery candidate of its own.
	if blocked.has(PROGRESS) or has_progress_file() or not _commit(PROGRESS, data):
		return false
	active_slot = int(data.active_slot)
	_other_slots = data.other_slots.duplicate(true)
	return true


func _number(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= minimum \
			and value <= maximum and value == floorf(value)


func _valid_flags(entries: Variant) -> bool:
	if not entries is Dictionary:
		return false
	for index: String in entries:
		if not index.is_valid_int() or not entries[index] is bool:
			return false
	return true


func _valid_slot(data: Dictionary, revision: int, save_format: int) -> bool:
	var keys := SLOT_KEYS.duplicate()
	if revision < 6:
		keys.erase("reopen")
	if revision < 5:
		keys.erase("seen")
	if revision < 4:
		keys.erase("passage")
	return data.size() == keys.size() and data.has_all(keys) \
			and data["started"] is bool and data["started"] and _number(data["progression_version"], revision, revision) \
			and _valid_campaign_flags(data, revision, save_format) \
			and _number(data["level"], 0, 100000) and data["session"] is Dictionary \
			and _valid_flags(data["record"]) and _valid_flags(data["retired"])


func _valid_campaign_flags(data: Dictionary, revision: int, save_format: int = VERSION) -> bool:
	if revision < 5:
		# The 100-puzzle campaign used a prefix count for passage.
		return revision < 4 or _number(data.get("passage"), 0, 11)
	var seen_mask := STORY_MASK if save_format >= 11 and revision >= 8 else ISLAND_AND_FINALE_MASK
	return _number(data.get("passage"), 0, ISLAND_AND_FINALE_MASK) \
			and _number(data.get("seen"), 0, seen_mask) \
			and (revision < 6 or _valid_flags(data.get("reopen")))


func _valid_slots(data: Dictionary) -> bool:
	if not _number(data.get("active_slot"), 0, SLOT_COUNT - 1) or not data.get("other_slots") is Dictionary:
		return false
	var others: Dictionary = data["other_slots"]
	if others.size() >= SLOT_COUNT:
		return false
	for key: String in others:
		if not key.is_valid_int() or key != str(int(key)) or int(key) < 0 or int(key) >= SLOT_COUNT \
				or int(key) == int(data["active_slot"]) or not others[key] is Dictionary \
				or not _valid_slot(others[key], int(data.progression_version), int(data.format)):
			return false
	return true


func _valid_progress(data: Dictionary) -> bool:
	if not _number(data.get("level"), 0, 100000) or not _valid_flags(data.get("record")):
		return false
	if not _number(data.get("progression_version", 0), 0, PROGRESSION_VERSION):
		return false
	if not data.get("started", false) is bool:
		return false
	if int(data.get("format", 0)) < SINGLE_CAMPAIGN_FORMAT:
		# The old formats stored scores. Validate them before importing only
		# completion and resuming the exact move history.
		if not data.get("retired", {}) is Dictionary:
			return false
		for key: String in ["bests", "best_stars", "legacy_bests"]:
			var entries: Variant = data.get(key, {})
			if not entries is Dictionary:
				return false
			for index: String in entries:
				if not index.is_valid_int() or not _number(entries[index], -1, 3 if key == "best_stars" else 2147483647):
					return false
		if not data.has("format"):
			return data.has("bests")
		if not data.has_all(["bests", "best_stars"]) or int(data.get("progression_version", 0)) >= 3:
			return false
	elif data.get("progression_version") != PROGRESSION_BY_FORMAT.get(int(data.format)) or not _valid_flags(data.get("retired")):
		return false
	if not _valid_campaign_flags(data, int(data.get("progression_version", 0)), int(data.get("format", 0))):
		return false
	if int(data.get("format", 0)) >= MULTI_CAMPAIGN_FORMAT and not _valid_slots(data):
		return false
	if not data.has_all(["started", "progression_version"]):
		return false
	if not data.get("achievements") is Dictionary or not data.get("session") is Dictionary:
		return false
	for key: String in data["achievements"]:
		if not data["achievements"][key] is bool or not data["achievements"][key]:
			return false
	return true


func _valid_settings(data: Dictionary) -> bool:
	for key: String in LOCAL_KEYS:
		if not data.has(key):
			continue
		var value: Variant = data[key]
		if key == "lang":
			if value not in LANGUAGE_NAMES:
				return false
		elif key == "anim_speed" or key.ends_with("_vol"):
			if not (value is float or value is int) or not is_finite(value):
				return false
			if key == "anim_speed":
				if value < 0.1 or value > 4.0:
					return false
			elif value < 0.0 or value > 1.0:
				return false
		elif not value is bool:
			return false
	return true


func _file_version(name: String) -> int:
	return SETTINGS_FORMAT if name == SETTINGS else VERSION


func _contents(path: String) -> Dictionary:
	# Keep a missing file distinct from a zero-byte file and a read error.
	if not FileAccess.file_exists(path):
		return {"missing": true}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 2097152:
		return {}
	var raw: String = file.get_as_text()
	file.close()
	return {"text": raw}


func _read(path: String, name: String) -> Dictionary:
	return _decode(_contents(path).get("text", ""), name)


func _decode(raw: String, name: String, protect_version: bool = false) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(raw) != OK or not json.data is Dictionary:
		return {}
	var data: Dictionary = json.data
	if data.has("format"):
		if not _number(data["format"], OLDEST_FORMAT, _file_version(name)):
			if protect_version:
				blocked[name] = true
			return {}
		var digest: Variant = data.get("checksum")
		data.erase("checksum")
		if not digest is String or digest != JSON.stringify(data).sha256_text():
			return {}
	elif name != PROGRESS:
		return {}
	if name == SETTINGS:
		# Discard retired options only after verifying the original checksum.
		data.erase("orbit_camera")
		data.erase("vibration")
		return data if data.has_all(LOCAL_KEYS) and _valid_settings(data) else {}
	return data if _valid_progress(data) and _valid_settings(data) else {}


func read(name: String) -> Dictionary:
	var data: Dictionary = _read_with_backup(name)
	if name == PROGRESS:
		# Legacy saves stay in slot 1. Only a validated multi-slot file may
		# select another slot, including when the primary was damaged.
		if int(data.get("format", 0)) >= MULTI_CAMPAIGN_FORMAT:
			active_slot = int(data["active_slot"])
			_other_slots = data["other_slots"].duplicate(true)
		else:
			active_slot = 0
			_other_slots = {}
	return data


# Upgrade all dormant profiles before writing the first post-upgrade save.
func migrate_slots(upgrade: Callable) -> void:
	for slot: String in _other_slots:
		upgrade.call(_other_slots[slot])


func _read_with_backup(name: String) -> Dictionary:
	var path: String = directory.path_join(name)
	blocked.erase(name)
	for suffix: String in ["", ".tmp", ".bak"]:
		var source := _contents(path + suffix)
		if source.is_empty():
			blocked[name] = true
			return {}
		if suffix.is_empty():
			_observed[path] = source
		if source.has("missing"):
			continue
		# An interrupted upgrade may have left the new format in .tmp.
		# Do not replace it with a readable but older backup.
		var data := _decode(source.text, name, true)
		if blocked.has(name):
			return {}
		if not data.is_empty():
			if not suffix.is_empty() and name == PROGRESS:
				recovered = true
			return data
	if FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak") \
			or (name == PROGRESS and has_progress_file()):
		blocked[name] = true
	return {}


func _snapshot(current: Dictionary) -> Dictionary:
	var snapshot: Dictionary = {}
	for key: String in SLOT_KEYS:
		snapshot[key] = current[key]
	return snapshot.duplicate(true)


func slot_data(index: int, current: Dictionary) -> Dictionary:
	if index < 0 or index >= SLOT_COUNT:
		return {}
	if index != active_slot:
		return _other_slots.get(str(index), {}).duplicate(true)
	if not current.has_all(SLOT_KEYS):
		return {}
	if not current["started"] and current["seen"] == 0 and current["level"] == 0 and current["record"].is_empty() \
			and current["session"].is_empty() and current["retired"].is_empty():
		return {}
	var snapshot: Dictionary = _snapshot(current)
	if not current["started"] and current["seen"] != 0:
		# The opening may be dismissed before the player chooses a puzzle.
		snapshot["session"] = {"arrival": true}
	snapshot["started"] = true
	return snapshot


func switch_slot(index: int, current: Dictionary, fresh: bool = false) -> Dictionary:
	if index < 0 or index >= SLOT_COUNT or not current.has_all(SLOT_KEYS) or not current.has("achievements"):
		return {}
	var target: Dictionary = slot_data(index, current)
	if fresh:
		# Claim the slot atomically, but keep it on the chart until the
		# player actually enters a puzzle. The first checkpoint replaces this.
		target = {"level": 0, "started": true, "record": {}, "retired": {},
			"session": {"arrival": true}, "progression_version": PROGRESSION_VERSION, "passage": 0, "seen": 0, "reopen": {}}
	if target.is_empty():
		return {}
	# A single cloud transaction covers both the outgoing checkpoint and
	# the incoming selection. Never publish an in-memory change before commit.
	var others: Dictionary = _other_slots.duplicate()
	others.erase(str(index))
	if index != active_slot:
		var outgoing: Dictionary = slot_data(active_slot, current)
		if not outgoing.is_empty():
			others[str(active_slot)] = outgoing
	var data: Dictionary = target.duplicate()
	data["achievements"] = current["achievements"]
	data["active_slot"] = index
	data["other_slots"] = others
	if not _commit(PROGRESS, data):
		return {}
	active_slot = index
	_other_slots = others
	return target


func write(name: String, fields: Dictionary) -> bool:
	if name == PROGRESS:
		if not fields.has_all(SLOT_KEYS) or not fields.has("achievements"):
			return false
		var data: Dictionary = _snapshot(fields)
		data["achievements"] = fields["achievements"]
		data["active_slot"] = active_slot
		data["other_slots"] = _other_slots
		return _commit(name, data)
	return _commit(name, fields.duplicate())


func _backup(source: String, path: String) -> bool:
	return DirAccess.copy_absolute(source, path + ".old") == OK \
			and DirAccess.rename_absolute(path + ".old", path + ".bak") == OK


func _commit(name: String, data: Dictionary) -> bool:
	if blocked.has(name):
		return false
	var path: String = directory.path_join(name)
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		return false
	data["format"] = _file_version(name)
	if name == PROGRESS and not _valid_progress(data):
		return false
	# Godot reads JSON integers as floats. Keep serialized bytes stable across reloads.
	var normalized: Dictionary = JSON.parse_string(JSON.stringify(data))
	normalized["checksum"] = JSON.stringify(normalized).sha256_text()
	var raw: String = JSON.stringify(normalized)
	var primary := _contents(path)
	if primary.get("text") == raw:
		_observed[path] = primary
		return true
	if primary.is_empty():
		return false
	# Compare before touching either recovery file, including the case where
	# both windows launched before the player had a profile.
	if primary != _observed.get(path, {"missing": true}):
		blocked[name] = true
		return false
	var temp: String = path + ".tmp"
	var has_primary := not primary.has("missing") and not _decode(primary.text, name).is_empty()
	# An interrupted launch can leave the only valid campaign in .tmp.
	# Protect every slot before opening that same path for writing.
	if not has_primary and not _read(temp, name).is_empty() and not _backup(temp, path):
		return false
	var file: FileAccess = FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(raw)
	file.flush()
	var status: Error = file.get_error()
	file.close()
	var ready: bool = status == OK and not _decode(raw, name).is_empty()
	var first_save: bool = not has_primary and not FileAccess.file_exists(path + ".bak")
	if ready and (has_primary or first_save):
		ready = _backup(path if has_primary else temp, path)
	# A different writer may have published a save or taken over the staging
	# file while we flushed and copied the backup. Only clean up our own data.
	if status == OK and _contents(temp).get("text") != raw:
		return false
	if ready and _contents(path) != primary:
		blocked[name] = true
	elif ready and DirAccess.rename_absolute(temp, path) == OK:
		_observed[path] = {"text": raw}
		return true
	# A rejected switch must not be picked up as a recovery candidate.
	DirAccess.remove_absolute(temp)
	if first_save and ready and _contents(path + ".bak").get("text") == raw:
		DirAccess.remove_absolute(path + ".bak")
	return false


static func signature(level: Dictionary) -> String:
	var layout: Array = []
	for key: String in ["map", "rings", "inside", "door", "drive", "relief", "ice"]:
		layout.append(level.get(key))
	if level.has("light"):
		layout.append(level.light)
	if level.has("moon"):
		layout.append(level.moon)
	return JSON.stringify(layout).sha256_text()


static func checkpoint(index: int, level: Dictionary, history: Array[Dictionary]) -> Dictionary:
	# An empty move log is an occupied board, distinct from a solved level.
	var keys: PackedStringArray = []
	for prior: Dictionary in history:
		keys.append(prior["_command"])
	var session := {"level": index, "layout": signature(level), "moves": "".join(keys)}
	if level.get("light") == "memory":
		session["single_landing"] = true
	if level.has("inside"):
		session["overflight"] = true
	return session


# Old histories contain board-local directions and relative camera turns.
# On a rotated board, realign the projection once and turn only the walking
# directions. An untouched checkpoint must still resume at zero steps.
static func _migrate_moves(sequence: String, upgrade: Dictionary) -> String:
	if not sequence.is_empty() and upgrade.has("approach"):
		# At Manual Switch the old east tile disappeared. After the setup
		# push, go south first to rejoin the same bridge approach.
		if upgrade.get("from") == SURFACE_UPGRADES[79].current and sequence.begins_with("RD"):
			sequence = "DR" + sequence.substr(2)
		return String(upgrade.approach) + sequence
	var rotation := int(upgrade.get("rotation", 0))
	var flip_rows := bool(upgrade.get("flip_rows", false))
	var first_moves: Dictionary = upgrade.get("first_moves", {})
	if sequence.is_empty() or (rotation == 0 and not flip_rows and first_moves.is_empty()):
		return sequence
	var moves := PackedStringArray()
	if rotation != 0:
		moves.append("E" if rotation > 0 else "Q")
	var first := true
	for key: String in sequence:
		var direction := PuzzleEngine.DIRS.find(key)
		if direction >= 0:
			if rotation != 0:
				key = PuzzleEngine.DIRS[posmod(direction + rotation, 4)]
			elif flip_rows and key in ["U", "D"]:
				key = "D" if key == "U" else "U"
			elif first:
				# The new L50 start joins each old path at its first destination.
				key = first_moves.get(key, key)
			first = false
		moves.append(key)
	return "".join(moves)


static func restore(index: int, level: Dictionary, session: Dictionary) -> Dictionary:
	# Rebuild the exact typed state and undo stack with the production rules.
	# No animation, record updates or achievements run during replay.
	if typeof(session.get("level")) not in [TYPE_INT, TYPE_FLOAT] or session.level != index \
			or not session.get("layout") is String:
		return {}
	var layout := signature(level)
	var changes: Array[Dictionary] = []
	# Resized decks keep board-local moves, including turns and undo. Walk
	# back through the explicit layout chain, applying older conversions
	# first. Unrelated replacements omit prior_layout and cannot opt in.
	if session.layout != layout and level.has("prior_layout"):
		layout = level.prior_layout
		changes.append({"from": layout, "approach": level.get("prior_approach", "")})
	if session.get("layout") != layout:
		var previous := int(level.get("previous_id", -1))
		var revision: Dictionary = SURFACE_UPGRADES.get(previous, {})
		if revision.get("current") == layout:
			changes.push_front(revision)
			layout = revision.alternate if session.layout == revision.get("alternate") else revision.from
		if session.get("layout") != layout:
			var upgrade: Dictionary = CHECKPOINT_UPGRADES.get(previous, {})
			if upgrade.get("current") != layout or session.get("layout") not in upgrade.old:
				return {}
			changes.push_front(upgrade)
	# Older versions recorded tiles underneath a beam too. Re-simulate
	# without the spurious water and keep any valid prefix of the old walk.
	var old_marks: bool = level.get("light") == "memory" and not session.has("single_landing")
	# On older boards a low courtyard could shield a flame behind it.
	var old_wall := level.has("inside") and not session.has("overflight")
	var sequence: Variant = session.get("moves")
	if not sequence is String or sequence.length() > MAX_MOVES:
		return {}
	for key: String in sequence:
		if key not in PuzzleEngine.GAME_KEYS:
			return {}
	var state: Dictionary = PuzzleEngine.initial(level)
	var history: Array[Dictionary] = []
	var turn: int = 0
	for change: Dictionary in changes:
		sequence = _migrate_moves(sequence, change)
	for key: String in sequence:
		# A migration can add a quarter-turn or a short walk to the old path.
		if history.size() >= MAX_MOVES:
			return {"state": state, "history": history, "turn": turn, "truncated": true}
		var op: Dictionary = PuzzleEngine.command_for(state, key)
		if op.has("error") or PuzzleEngine.remaining(op["state"]) == 0:
			# Never jump past an invalid move or award a win during migration.
			if (not changes.is_empty() or old_marks or old_wall) and not history.is_empty():
				return {"state": state, "history": history, "turn": turn, "truncated": true}
			return {}
		var before: Dictionary = state.duplicate()
		before["_command"] = key
		history.append(before)
		turn += int(op.get("spin", 0))
		state = op["state"]
	return {"state": state, "history": history, "turn": turn}
