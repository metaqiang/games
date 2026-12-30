extends RefCounted

# Each row contains the island lock reason, completion title and pause label.
const STRINGS := {
	"zh": ["完整版开放", "试玩完成", "试玩版"],
	"zh_TW": ["完整版開放", "試玩完成", "試玩版"],
	"en": ["Full game only", "Demo complete", "Demo"],
	"ja": ["製品版で解放", "体験版クリア", "体験版"],
	"ko": ["전체 버전에서 열림", "체험판 완료", "체험판"],
	"fr": ["Jeu complet requis", "Démo terminée", "Démo"],
	"de": ["Nur in der Vollversion", "Demo geschafft", "Demo"],
	"es": ["Solo en el juego completo", "Demo completada", "Demo"],
	"it": ["Solo nel gioco completo", "Demo completata", "Demo"],
	"pt_BR": ["Só no jogo completo", "Demo concluída", "Demo"],
	"pl": ["Tylko w pełnej wersji", "Demo ukończone", "Demo"],
	"ru": ["Только в полной версии", "Демо пройдено", "Демо"],
}

const FIELDS := ["future", "ending", "more", "preview", "wish", "buy", "imported", "continue", "carry", "choose"]
const PREVIEW_ISLANDS := [1, 3, 4, 5, 6, 7, 8]
const COPY := {
	"zh": ["未来航线", "月光还在向远方流去", "还有 7 座岛屿、63 道谜题等你点亮。", "预览完整版", "前往 Steam 加入愿望单", "前往 Steam 购买完整版", "已继承试玩进度", "继续探索", "首次在本机打开完整版，可接着试玩进度继续。", "任选一关，提前体验远方岛屿的机关。", "移动金院", "传送门", "镜像", "回声水滴", "影桥摆渡", "连锁爆破", "月冰滑行"],
	"zh_TW": ["未來航線", "月光仍向遠方流去", "還有 7 座島嶼、63 道謎題等你點亮。", "預覽完整版", "前往 Steam 加入願望清單", "前往 Steam 購買完整版", "已繼承試玩進度", "繼續探索", "首次在本機開啟完整版，可接續試玩進度。", "任選一關，搶先體驗遠方島嶼的機關。", "移動金院", "傳送門", "鏡像", "回聲水滴", "影橋擺渡", "連鎖爆破", "月冰滑行"],
	"en": ["Routes Ahead", "Moonlight flows on", "7 more islands and 63 new puzzles await.", "Preview the full game", "Wishlist on Steam", "Buy on Steam", "Demo progress imported", "Keep exploring", "On this device, a new full game can pick up where you left off.", "Pick a puzzle to try a mechanic from a distant island.", "Moving courtyards", "Portals", "Reflections", "Echo droplets", "Riding shadows", "Chain reactions", "Moon ice"],
	"ja": ["未来の航路", "月の光は、さらに遠くへ", "この先には、あと7つの島と63問の謎。", "製品版をのぞく", "Steamのウィッシュリストに追加", "Steamで製品版を購入", "体験版の進行状況を引き継ぎました", "探索を続ける", "この端末で初めて製品版を起動すると、続きから遊べます。", "好きな謎を選んで、遠い島の仕掛けを体験しよう。", "動く金の庭", "転送門", "鏡像", "こだまのしずく", "影の橋渡り", "連鎖爆発", "月氷の滑走"],
	"ko": ["미래의 항로", "달빛은 더 멀리 흐른다", "섬 7개와 퍼즐 63개가 더 기다리고 있어요.", "전체 버전 미리 보기", "Steam 찜 목록에 추가", "Steam에서 구매", "체험판 진행 상황을 불러왔어요", "계속 탐험하기", "이 기기에서 전체 버전을 처음 시작하면 이어서 할 수 있어요.", "퍼즐을 골라 먼 섬의 장치를 미리 체험해 보세요.", "움직이는 황금 뜰", "차원문", "거울상", "메아리 물방울", "그림자 다리 타기", "연쇄 폭발", "달얼음 활주"],
	"fr": ["Nouveaux horizons", "Le clair de lune poursuit sa course", "Encore 7 îles à explorer et 63 énigmes à résoudre.", "Aperçu du jeu complet", "Liste de souhaits Steam", "Acheter sur Steam", "Progression de la démo importée", "Continuer à explorer", "Sur cet appareil, vous pourrez reprendre votre partie au premier lancement du jeu complet.", "Choisissez une énigme pour découvrir un mécanisme des îles lointaines.", "Cours mobiles", "Portails", "Reflets", "Gouttes en écho", "Ponts mouvants", "Explosions en chaîne", "Glace lunaire"],
	"de": ["Neue Routen", "Das Mondlicht fließt weiter", "7 weitere Inseln und 63 neue Rätsel warten auf dich.", "Blick in die Vollversion", "Auf die Steam-Wunschliste", "Auf Steam kaufen", "Demospielstand übernommen", "Weiter erkunden", "Beim ersten Start auf diesem Gerät kann die Vollversion deinen Spielstand übernehmen.", "Wähle ein Rätsel und entdecke eine Spielidee von einer fernen Insel.", "Bewegliche Höfe", "Portale", "Spiegelbilder", "Echotropfen", "Schattenfähren", "Kettenreaktionen", "Mondeis"],
	"es": ["Nuevas rutas", "La luz de la luna sigue fluyendo", "Te esperan 7 islas más y 63 nuevos puzles.", "Ver el juego completo", "Lista de deseados de Steam", "Comprar en Steam", "Progreso de la demo importado", "Seguir explorando", "Al iniciar el juego completo por primera vez en este dispositivo, podrás seguir tu partida.", "Elige un puzle para probar una mecánica de las islas lejanas.", "Patios móviles", "Portales", "Reflejos", "Gotas de eco", "Puentes de sombra", "Explosiones en cadena", "Hielo lunar"],
	"it": ["Nuove rotte", "Il chiaro di luna scorre ancora", "Ti aspettano altre 7 isole e 63 nuovi enigmi.", "Anteprima del gioco completo", "Lista dei desideri di Steam", "Acquista su Steam", "Progressi della demo importati", "Continua a esplorare", "Al primo avvio del gioco completo su questo dispositivo puoi riprendere la partita.", "Scegli un enigma per scoprire una meccanica delle isole lontane.", "Cortili mobili", "Portali", "Riflessi", "Gocce d’eco", "Ponti d’ombra", "Esplosioni a catena", "Ghiaccio lunare"],
	"pt_BR": ["Novas rotas", "O luar segue seu curso", "Mais 7 ilhas e 63 novos enigmas esperam por você.", "Prévia do jogo completo", "Lista de desejos do Steam", "Comprar no Steam", "Progresso da demo importado", "Continuar explorando", "Ao abrir o jogo completo pela primeira vez neste dispositivo, você pode continuar de onde parou.", "Escolha um enigma para experimentar uma mecânica das ilhas distantes.", "Pátios móveis", "Portais", "Reflexos", "Gotas de eco", "Pontes de sombra", "Explosões em cadeia", "Gelo lunar"],
	"pl": ["Nowe szlaki", "Blask księżyca płynie dalej", "Czeka na ciebie jeszcze 7 wysp i 63 zagadki.", "Zobacz pełną wersję", "Lista życzeń na Steam", "Kup na Steam", "Wczytano postępy z dema", "Odkrywaj dalej", "Przy pierwszym uruchomieniu pełnej wersji na tym urządzeniu możesz kontynuować grę.", "Wybierz zagadkę i poznaj jedną z mechanik odległych wysp.", "Ruchome dziedzińce", "Portale", "Odbicia", "Krople echa", "Mosty z cienia", "Reakcje łańcuchowe", "Księżycowy lód"],
	"ru": ["Новые маршруты", "Лунный свет струится вдаль", "Впереди ещё 7 островов и 63 головоломки.", "Обзор полной версии", "В список желаемого Steam", "Купить в Steam", "Прогресс демоверсии перенесён", "Продолжить путь", "При первом запуске полной версии на этом устройстве можно продолжить игру с места остановки.", "Выберите головоломку и попробуйте одну из механик дальних островов.", "Подвижные дворы", "Порталы", "Отражения", "Капли эха", "Мосты из теней", "Цепные взрывы", "Лунный лёд"],
}
