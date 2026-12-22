# La tripulación (propuesta 4): lo que dicen los robots, sus parejas y peticiones, y su interfaz.
# (es, en, zh, pt, ko, ja). El tono de cada robot, en s_robots.py.

# ------------------------------------------------------------------ cada robot
# come: le pides que venga            talent: usa su talento        cant: le señalas algo que no sabe abrir
# night_ok / night_bad: la noche fue tranquila o dolió              part: {x} es la pieza de la nave que ha vuelto
# trip: vuelve de una salida larga    sad: {n} está de mal ánimo    low: quien está mal es el propio robot
# core: su núcleo, antes de despertar                               field: qué aporta fuera, para la ficha
ROB = {
    "brisa": {
        "come": ("¿De paseo? ¡Voy contigo!", "A walk? I'm coming with you!", "去散步吗？我跟你一起！", "Um passeio? Vou com você!", "산책 가? 같이 갈게!", "お散歩？ 一緒に行く！"),
        "talent": ("Abro las alas y te lo traigo.", "Wings out. I'll bring it to you.", "我张开翅膀，给你带回来。", "Abro as asas e trago para você.", "날개를 펴고 가져다줄게.", "羽を広げて、取ってくるね。"),
        "cant": ("Esto pesa más que el viento. Yo no puedo.", "That's heavier than the wind. I can't.", "这比风重多了，我不行。", "Isso pesa mais que o vento. Eu não consigo.", "바람보다 무거워. 난 못 해.", "風より重いの。私には無理。"),
        "night_ok": ("Anoche no se oía más que el viento. Qué bien dormimos.", "Last night there was only the wind. We slept so well.", "昨晚只听得见风声。大家都睡得真好。", "Ontem à noite só se ouvia o vento. Dormimos tão bem.", "어젯밤엔 바람 소리뿐이었어. 다들 푹 잤지.", "昨夜は風の音だけだった。みんなよく眠れたね。"),
        "night_bad": ("Anoche el viento olía a chispa quemada. No me gustó.", "Last night the wind smelled of burnt spark. I didn't like it.", "昨晚的风里有烧焦的火花味。我不喜欢。", "Ontem à noite o vento cheirava a faísca queimada. Não gostei.", "어젯밤 바람에선 불꽃 탄내가 났어. 싫었어.", "昨夜の風は焦げた火花の匂いがした。いやだったな。"),
        "part": ("¡Hemos recuperado {x}! ¿Oyes cómo canta el casco?", "We got {x} back! Can you hear the hull singing?", "我们找回了{x}！听见船体在唱歌吗？", "Recuperamos {x}! Está ouvindo o casco cantar?", "{x}, 되찾았어! 선체가 노래하는 소리 들려?", "{x}を取り戻したね！ 船体が歌ってるの、聞こえる？"),
        "trip": ("Todavía tengo polvo de camino en las alas. ¿Repetimos?", "I still have road dust on my wings. Again soon?", "我翅膀上还沾着路上的尘土呢。下次再去？", "Ainda tenho poeira da estrada nas asas. Vamos de novo?", "날개에 아직 길 먼지가 묻어 있어. 또 갈까?", "まだ羽に旅の埃がついてる。また行こうね？"),
        "sad": ("{n} lleva un rato sin mirar al cielo. Algo le pasa.", "{n} hasn't looked at the sky in a while. Something's wrong.", "{n}好久没抬头看天了，肯定有心事。", "{n} não olha para o céu faz tempo. Tem algo errado.", "{n}, 한참 하늘을 안 봐. 무슨 일 있나 봐.", "{n}、しばらく空を見てないの。何かあったみたい。"),
        "low": ("Hoy no me levanta ni un huracán.", "Not even a hurricane could lift me today.", "今天就算刮飓风也吹不起我。", "Hoje nem um furacão me levanta.", "오늘은 태풍이 와도 못 일어나겠어.", "今日は嵐が来ても浮かべない気分。"),
        "core": ("…una corriente de aire… ¿quién ha abierto la ventana?", "…a draught… who opened the window?", "……有风……谁开了窗？", "…uma corrente de ar… quem abriu a janela?", "…바람이 들어오네… 누가 창문을 열었어?", "……風が入ってくる……誰か窓を開けた？"),
        "field": ("Planea: te trae lo que hay al otro lado del agua o en lo más alto.", "Glides: brings you what lies across the water or up high.", "会滑翔：替你取来水对岸或高处的东西。", "Plana: traz o que está do outro lado da água ou lá no alto.", "활공합니다. 물 건너나 높은 곳의 물건을 가져다줍니다.", "滑空できる。水の向こうや高い所の物を取ってきてくれる。"),
    },
    "kobalt": {
        "come": ("Bah. Voy. Que haya roca.", "Bah. Coming. There'd better be rock.", "哼。走。最好有石头。", "Bah. Vou. Que tenha rocha.", "흥. 간다. 바위는 있겠지.", "フン。行く。岩があるならな。"),
        "talent": ("Aparta. Esto cae.", "Stand back. This comes down.", "让开。它要塌了。", "Sai da frente. Isso cai.", "비켜. 무너뜨린다.", "どけ。これは崩す。"),
        "cant": ("No es roca. No es mío.", "Not rock. Not mine.", "不是石头。不归我管。", "Não é rocha. Não é comigo.", "바위 아니다. 내 일 아니다.", "岩じゃない。俺の仕事じゃない。"),
        "night_ok": ("Noche oscura. Tranquila. Perfecta.", "Dark night. Quiet. Perfect.", "夜黑。安静。完美。", "Noite escura. Calma. Perfeita.", "어두운 밤. 조용했다. 완벽.", "暗い夜。静か。完璧。"),
        "night_bad": ("Chispas. Rompieron cosas. Las rompo yo.", "Chispas. They broke things. I'll break them.", "奇斯帕。弄坏了东西。我去弄坏它们。", "Chispas. Quebraram coisas. Eu quebro elas.", "치스파. 물건을 부쉈다. 내가 부숴 주지.", "チスパ。物を壊した。次は俺が壊す。"),
        "part": ("Ya está {x}. Buen metal. Lo he lamido.", "Got {x}. Good metal. I licked it.", "{x}，到手。好金属。我舔过了。", "Já temos {x}. Bom metal. Eu lambi.", "{x}, 찾았다. 좋은 금속. 핥아 봤다.", "{x}、戻った。いい金属だ。なめてみた。"),
        "trip": ("Mucho andar. Buena piedra. No me quejo.", "Lots of walking. Good stone. No complaints.", "走了很多路。石头不错。没意见。", "Muita caminhada. Boa pedra. Não reclamo.", "많이 걸었다. 돌은 좋았다. 불만 없다.", "よく歩いた。石は良かった。文句はない。"),
        "sad": ("{n} está gris. Dale una piedra. O descanso.", "{n} looks grey. Give them a rock. Or rest.", "{n}灰头土脸的。给块石头。或者让它歇着。", "{n} está cinza. Dá uma pedra. Ou descanso.", "{n}, 잿빛이다. 돌을 줘라. 아니면 쉬게 해.", "{n}、元気がない。石をやれ。休ませるのもいい。"),
        "low": ("Pico torcido. Día torcido.", "Bent pick. Bent day.", "镐弯了。日子也歪了。", "Picareta torta. Dia torto.", "곡괭이가 휘었다. 하루도 휘었다.", "ツルハシが曲がった。今日も曲がってる。"),
        "core": ("…está oscuro. Bien. No molestar.", "…it's dark. Good. Do not disturb.", "……好黑。很好。别打扰。", "…está escuro. Ótimo. Não perturbe.", "…어둡군. 좋아. 건드리지 마.", "……暗いな。いい。起こすな。"),
        "field": ("Rompe las rocas que tapan alijos y túneles.", "Breaks the rocks blocking caches and tunnels.", "能砸开挡住物资箱和隧道的岩石。", "Quebra as rochas que tapam caixas e túneis.", "보급 상자와 터널을 막은 바위를 부숩니다.", "物資箱やトンネルをふさぐ岩を砕ける。"),
    },
    "pixel": {
        "come": ("¡¡SÍ!! ¡Voy delante! ¡Yo primero!", "YES!! I'll go ahead! Me first!", "好耶！！我走前面！我第一！", "SIM!! Vou na frente! Eu primeiro!", "좋아!! 내가 앞장설게! 내가 먼저!", "やったー！！ 私が前を行く！ 一番乗り！"),
        "talent": ("¡Ahí hay algo! ¡Lo he visto YO!", "There's something there! I saw it FIRST!", "那里有东西！是我先看到的！", "Tem algo ali! EU que vi!", "저기 뭐가 있어! 내가 찾았어!", "あそこに何かある！ 私が見つけたの！"),
        "cant": ("¡Lo empujo, lo empujo! …No se mueve.", "I'm pushing, I'm pushing! …It won't budge.", "我推，我推！……推不动。", "Tô empurrando, tô empurrando! …Não se mexe.", "밀고 있어, 밀고 있어! …안 움직여.", "押してる、押してるよ！ ……動かない。"),
        "night_ok": ("¡Anoche no pasó NADA! ¡Qué aburrido! ¡Digo, qué bien!", "NOTHING happened last night! So boring! I mean, great!", "昨晚什么都没发生！好无聊！我是说，太好了！", "Ontem à noite não aconteceu NADA! Que chato! Digo, que bom!", "어젯밤엔 아무 일도 없었어! 심심해! 아니, 다행이야!", "昨夜は何も起きなかった！ つまんない！ じゃなくて、よかった！"),
        "night_bad": ("¿Viste las chispas de anoche? ¡Eran MUCHÍSIMAS!", "Did you see last night's chispas? There were SO MANY!", "你看到昨晚的奇斯帕了吗？好多好多！", "Você viu as chispas de ontem à noite? Eram MUITAS!", "어젯밤 치스파 봤어? 엄청 많았어!", "昨夜のチスパ見た？ ものすごい数だったよ！"),
        "part": ("¡Tenemos {x}! ¡Ya casi volamos! ¡CASI!", "We have {x}! We're almost flying! ALMOST!", "我们有{x}了！快能飞了！快了！", "Temos {x}! Já quase voamos! QUASE!", "{x}, 찾았다! 이제 곧 날아! 거의 다 됐어!", "{x}ゲット！ もうすぐ飛べる！ もうすぐ！"),
        "trip": ("¿Y si volvemos a salir? ¿Ahora? ¿Y ahora?", "What if we go out again? Now? How about now?", "我们再出去吧？现在？那现在呢？", "E se a gente sair de novo? Agora? E agora?", "또 나갈까? 지금? 그럼 지금?", "また出かけない？ 今？ じゃあ今は？"),
        "sad": ("¡{n} no me ha seguido el juego! ¡Está fatal!", "{n} wouldn't play along! That's really bad!", "{n}都不陪我玩了！情况很糟！", "{n} não entrou na brincadeira! Está péssimo!", "{n}, 내 장난을 안 받아 줘! 큰일이야!", "{n}が遊んでくれないの！ 重症だよ！"),
        "low": ("No tengo ganas de correr. ¿Estaré rota?", "I don't feel like running. Am I broken?", "我不想跑步。我是不是坏了？", "Não tenho vontade de correr. Será que quebrei?", "뛰고 싶지가 않아. 나 고장 났나?", "走る気がしない。私、壊れたのかな？"),
        "core": ("…¿ya? ¿ya puedo? ¿y ahora? ¿YA?", "…now? can I? how about now? NOW?", "……好了吗？可以了吗？现在呢？好了吗？", "…já? já posso? e agora? JÁ?", "…이제? 이제 돼? 지금은? 이제?", "……もう？ もういい？ 今は？ もういい？"),
        "field": ("Va por delante y marca en el mapa ecos, núcleos y escondites.", "Runs ahead and marks echoes, cores and hiding places on the map.", "跑在前面，把回响、核心和隐藏地点标在地图上。", "Vai na frente e marca no mapa ecos, núcleos e esconderijos.", "앞서 달리며 메아리, 코어, 숨은 장소를 지도에 표시합니다.", "先に走って、エコーやコア、隠し場所を地図に記す。"),
    },
    "orbita": {
        "come": ("Trabajo de campo. Acepto. Llevo la libreta.", "Fieldwork. Accepted. I'll bring my notebook.", "野外考察。接受。我带上笔记本。", "Trabalho de campo. Aceito. Levo o caderno.", "현장 조사라. 수락할게. 수첩 챙겼어.", "野外調査ね。承諾するわ。ノートも持った。"),
        "talent": ("Tecnología uriana. Observa y aprende.", "Urian technology. Watch and learn.", "乌里安科技。看好了，学着点。", "Tecnologia uriana. Observe e aprenda.", "우리안 기술이야. 잘 보고 배워.", "ウリアンの技術よ。見て学びなさい。"),
        "cant": ("Probabilidad de éxito: 0 %. Busca a otro.", "Probability of success: 0%. Find someone else.", "成功概率：0%。另请高明。", "Probabilidade de sucesso: 0 %. Procure outro.", "성공 확률 0%. 다른 로봇을 찾아봐.", "成功確率0%。ほかを当たって。"),
        "night_ok": ("Noche sin incidentes. Mis cálculos eran correctos. Como siempre.", "Uneventful night. My calculations were right. As usual.", "昨夜平安无事。我的计算又对了。一如既往。", "Noite sem incidentes. Meus cálculos estavam certos. Como sempre.", "사건 없는 밤. 내 계산이 맞았어. 늘 그렇듯.", "異常なしの夜。私の計算どおり。いつものことね。"),
        "night_bad": ("Anoche hubo daños. He dibujado un gráfico. Es un gráfico triste.", "There was damage last night. I drew a chart. It's a sad chart.", "昨晚有损失。我画了张图表。一张悲伤的图表。", "Houve danos ontem à noite. Fiz um gráfico. É um gráfico triste.", "어젯밤 피해가 있었어. 그래프를 그렸는데, 슬픈 그래프야.", "昨夜は被害が出たわ。グラフにしたの。悲しいグラフよ。"),
        "part": ("Recuperado: {x}. La Errante está más completa y yo, más tranquila.", "Recovered: {x}. The Errante is more complete, and I am calmer.", "已回收：{x}。Errante 更完整了，我也更安心了。", "Recuperado: {x}. A Errante está mais completa, e eu, mais tranquila.", "회수 완료: {x}. Errante는 더 온전해졌고, 난 더 마음이 놓여.", "回収済み：{x}。Erranteは完成に近づき、私は安心したわ。"),
        "trip": ("Salida provechosa. Tengo once páginas de notas y una hoja pegada.", "A productive outing. I have eleven pages of notes and a leaf stuck to me.", "收获颇丰的外出。记了十一页笔记，身上还粘了片叶子。", "Saída proveitosa. Tenho onze páginas de notas e uma folha grudada.", "유익한 외출이었어. 메모 열한 쪽에 나뭇잎 한 장이 붙었네.", "有意義な外出だったわ。メモ11ページと、くっついた葉っぱ1枚。"),
        "sad": ("El rendimiento de {n} ha caído. Diagnóstico: tristeza. Prescribo descanso.", "{n}'s output has dropped. Diagnosis: sadness. I prescribe rest.", "{n}的效率下降了。诊断：难过。处方：休息。", "O rendimento de {n} caiu. Diagnóstico: tristeza. Receito descanso.", "{n}의 효율이 떨어졌어. 진단: 슬픔. 처방: 휴식.", "{n}の効率が落ちているわ。診断、悲しみ。処方、休息。"),
        "low": ("Error 404: ganas no encontradas.", "Error 404: motivation not found.", "错误 404：未找到干劲。", "Erro 404: vontade não encontrada.", "오류 404: 의욕을 찾을 수 없음.", "エラー404、やる気が見つかりません。"),
        "core": ("…arranque pendiente. Llevo la cuenta de cada segundo que tardas.", "…boot pending. I'm counting every second you take.", "……等待启动。你耽误的每一秒我都记着呢。", "…inicialização pendente. Estou contando cada segundo de atraso.", "…부팅 대기 중. 네가 늦는 1초 1초를 세고 있어.", "……起動待ち。遅れた秒数は全部数えているわ。"),
        "field": ("Enciende las máquinas urianas y saca más de las sondas.", "Powers up Urian machines and gets more out of old probes.", "能启动乌里安机器，还能从旧探测器里得到更多。", "Liga as máquinas urianas e aproveita mais as sondas.", "우리안 기계를 켜고 낡은 탐사선에서 더 많이 얻습니다.", "ウリアンの機械を動かし、古い探査機からより多くを得る。"),
    },
    "musgo": {
        "come": ("Vale… pero mirando… las plantas.", "Okay… but let's look… at the plants.", "好……不过路上……要看看植物。", "Tá bom… mas olhando… as plantas.", "그래… 대신 가면서… 풀도 보자.", "いいよ……でも、植物を……見ながらね。"),
        "talent": ("Shh… la estoy despertando.", "Shh… I'm waking it up.", "嘘……我在叫醒它。", "Shh… estou acordando ela.", "쉿… 깨우는 중이야.", "しーっ……起こしてるところ。"),
        "cant": ("Esto… no está vivo. No me escucha.", "This… isn't alive. It can't hear me.", "这个……不是活的。它听不见我。", "Isso… não está vivo. Não me escuta.", "이건… 살아 있지 않아. 내 말을 못 들어.", "これは……生きてない。ぼくの声が届かない。"),
        "night_ok": ("Qué noche… tan suave. Crecieron dos hojas.", "What a… gentle night. Two leaves grew.", "多么……温柔的夜晚。长出了两片叶子。", "Que noite… tão suave. Cresceram duas folhas.", "참… 포근한 밤이었어. 잎이 두 장 자랐어.", "とても……やさしい夜だった。葉っぱが二枚、伸びたよ。"),
        "night_bad": ("Anoche… pisaron los brotes. Los he vendado.", "Last night… they trampled the sprouts. I bandaged them.", "昨晚……嫩芽被踩了。我给它们包扎好了。", "Ontem à noite… pisaram nos brotos. Eu os enfaixei.", "어젯밤… 새싹이 밟혔어. 붕대를 감아 줬어.", "昨夜……芽が踏まれちゃった。包帯を巻いておいたよ。"),
        "part": ("Ya tenemos {x}… Hazle un hueco… a mis macetas.", "We have {x} now… Leave some room… for my pots.", "我们有{x}了……记得……给我的花盆留个位置。", "Já temos {x}… Deixe um espaço… para os meus vasos.", "{x}… 되찾았네. 내 화분 자리도… 남겨 줘.", "{x}、戻ったね……ぼくの鉢の場所も……空けておいて。"),
        "trip": ("Fuimos lejos… Traje una semilla… en la rodilla.", "We went far… I brought back a seed… in my knee.", "我们走了好远……我膝盖里……带回一颗种子。", "Fomos longe… Trouxe uma semente… no joelho.", "멀리 갔었지… 무릎에… 씨앗을 하나 달고 왔어.", "遠くまで行ったね……膝に……種をひとつ、つけてきた。"),
        "sad": ("{n}… está mustio. Necesita sol. O compañía.", "{n}… is wilting. Needs sunlight. Or company.", "{n}……蔫了。需要阳光，或者陪伴。", "{n}… está murchando. Precisa de sol. Ou de companhia.", "{n}… 시들시들해. 햇빛이 필요해. 아니면 친구가.", "{n}……しおれてる。お日さまがいるね。それか、話し相手。"),
        "low": ("Hoy… me quedaría en la maceta.", "Today… I'd rather stay in my pot.", "今天……我想待在花盆里。", "Hoje… eu ficaria no vaso.", "오늘은… 화분 속에 있고 싶어.", "今日は……鉢の中にいたいな。"),
        "core": ("…cinco minutos más… o cinco años…", "…five more minutes… or five years…", "……再睡五分钟……或者五年……", "…mais cinco minutos… ou cinco anos…", "…5분만 더… 아니면 5년…", "……あと5分……それか、5年……"),
        "field": ("Despierta raíces que hacen de puente y jardines escondidos.", "Wakes roots that become bridges, and hidden gardens.", "能唤醒化作桥梁的树根和隐秘的花园。", "Desperta raízes que viram pontes e jardins escondidos.", "다리가 되는 뿌리와 숨은 정원을 깨웁니다.", "橋になる根や、隠れた庭を目覚めさせる。"),
    },
    "chatarra": {
        "come": ("¿A medias? ¡Entonces voy, socio!", "Fifty-fifty? Then I'm in, partner!", "五五分？那我去，伙计！", "Meio a meio? Então eu vou, parceiro!", "반반 나누는 거지? 그럼 간다, 친구!", "山分けかい？ なら行くぜ、相棒！"),
        "talent": ("Esto lo tiran y es oro, socio.", "They throw this away, and it's gold, partner.", "别人扔掉的，可都是金子啊，伙计。", "Jogam isso fora e é ouro, parceiro.", "남들은 버려도 이건 금이야, 친구.", "捨てられてるが、こいつは金だぜ、相棒。"),
        "cant": ("De eso no trato, socio. Ni con descuento.", "I don't deal in that, partner. Not even at a discount.", "这个我不做，伙计。打折也不做。", "Com isso eu não trabalho, parceiro. Nem com desconto.", "그건 내 취급 품목이 아니야, 친구. 할인해도 안 돼.", "そいつは扱ってないぜ、相棒。値引きしてもな。"),
        "night_ok": ("Noche sin pérdidas. Eso, en mi libro, es ganar.", "A night with no losses. In my book, that's profit.", "一夜没亏本。在我的账本里，这就算赚。", "Noite sem prejuízo. No meu livro, isso é lucro.", "손해 없는 밤이라. 내 장부에선 그게 이익이지.", "損のない夜だった。俺の帳簿じゃ、それが儲けってもんだ。"),
        "night_bad": ("¡Las chispas de anoche no pagaron nada! ¡Ladronas!", "Last night's chispas didn't pay for a thing! Thieves!", "昨晚那些奇斯帕一分钱没付！全是小偷！", "As chispas de ontem à noite não pagaram nada! Ladras!", "어젯밤 치스파들, 한 푼도 안 냈어! 도둑놈들!", "昨夜のチスパども、一銭も払ってねえ！ 泥棒だ！"),
        "part": ("¿Has visto {x}? No, no lo vendo. Era una pregunta.", "Seen {x}? No, not selling it. Just asking.", "看到{x}了吗？不，我不卖。随便问问。", "Já viu {x}? Não, não estou vendendo. Era só uma pergunta.", "{x}, 봤어? 아니, 안 팔아. 그냥 물어본 거야.", "{x}、見たかい？ いや、売らねえよ。聞いただけだ。"),
        "trip": ("Un viaje, tres tratos. Con dos piedras y un árbol.", "One trip, three deals. With two rocks and a tree.", "一趟路，三笔买卖。和两块石头、一棵树。", "Uma viagem, três negócios. Com duas pedras e uma árvore.", "여행 한 번에 거래 세 건. 돌 둘, 나무 하나랑.", "旅一回で商談三つ。石二つと木一本が相手だ。"),
        "sad": ("{n} no ha regateado hoy. Eso es grave, socio.", "{n} didn't haggle today. That's serious, partner.", "{n}今天都没讨价还价。这很严重，伙计。", "{n} não pechinchou hoje. Isso é grave, parceiro.", "{n}, 오늘 흥정을 안 하더라고. 심각해, 친구.", "{n}が今日は値切らなかった。こりゃ深刻だぜ、相棒。"),
        "low": ("Hoy lo vendo todo. Hasta las ganas.", "I'm selling everything today. Even my will to work.", "今天什么都卖。连干劲都卖。", "Hoje vendo tudo. Até a vontade.", "오늘은 다 팔아. 의욕까지도.", "今日は全部売る。やる気までな。"),
        "core": ("…¿cuánto por despertarme? Acepto pagos por adelantado.", "…how much to wake me? I take payment up front.", "……叫醒我出多少钱？接受预付款。", "…quanto para me acordar? Aceito pagamento adiantado.", "…나를 깨우는 값은 얼마지? 선불도 받아.", "……起こすのにいくら出す？ 前払いも歓迎だ。"),
        "field": ("Saca más de los restos y consigue mejores precios.", "Gets more out of debris and strikes better prices.", "能从残骸里拿到更多，还能谈到更好的价格。", "Tira mais dos destroços e consegue preços melhores.", "잔해에서 더 많이 얻고 더 좋은 값에 거래합니다.", "残骸からより多くを得て、有利な値段で取引する。"),
    },
    "vigia": {
        "come": ("Escolta asignada. No te separes de mi luz.", "Escort assigned. Stay within my light.", "护卫任务确认。别离开我的光。", "Escolta designada. Não saia da minha luz.", "호위 임무 확인. 내 빛에서 벗어나지 마라.", "護衛任務、了解。俺の光から離れるな。"),
        "talent": ("Luz a máxima potencia. Fuera de aquí, bichos.", "Light at full power. Clear out, critters.", "灯光全开。滚开，小虫子。", "Luz na potência máxima. Fora daqui, bichos.", "조명 최대 출력. 썩 꺼져라, 벌레들.", "ライト最大出力。失せろ、虫ども。"),
        "cant": ("Objeto sospechoso. No tengo autorización para tocarlo.", "Suspicious object. I'm not cleared to touch it.", "可疑物体。我没有权限触碰。", "Objeto suspeito. Não tenho autorização para tocar nele.", "수상한 물체다. 만질 권한이 없다.", "不審物だ。触る許可は出ていない。"),
        "night_ok": ("Noche sin bajas. Demasiado tranquila. Doblaré la guardia.", "No casualties last night. Too quiet. I'll double the watch.", "昨夜无伤亡。太安静了。我要加倍警戒。", "Noite sem baixas. Calma demais. Vou dobrar a guarda.", "피해 없는 밤. 너무 조용하다. 경계를 두 배로 늘린다.", "昨夜は被害なし。静かすぎる。警備を倍にする。"),
        "night_bad": ("Anoche rompieron el perímetro. No volverá a pasar.", "They breached the perimeter last night. It won't happen again.", "昨晚防线被突破了。不会再有下次。", "Romperam o perímetro ontem à noite. Não vai se repetir.", "어젯밤 방어선이 뚫렸다. 다시는 없을 거다.", "昨夜、防衛線を破られた。二度とさせん。"),
        "part": ("Asegurado: {x}. Dormiré encima.", "Secured: {x}. I'll sleep on top of it.", "已确保安全：{x}。我会睡在上面守着。", "Garantido: {x}. Vou dormir em cima.", "확보 완료: {x}. 그 위에서 자겠다.", "確保した：{x}。上で寝て見張る。"),
        "trip": ("Misión cumplida. Conté 63 amenazas. 62 eran arbustos.", "Mission complete. I counted 63 threats. 62 were bushes.", "任务完成。共发现 63 个威胁，其中 62 个是灌木。", "Missão cumprida. Contei 63 ameaças. 62 eram arbustos.", "임무 완료. 위협 63개를 셌다. 62개는 덤불이었다.", "任務完了。脅威は63。うち62は茂みだった。"),
        "sad": ("{n} baja la guardia. Moral en nivel naranja.", "{n} is letting their guard down. Morale at orange level.", "{n}放松了警惕。士气：橙色级别。", "{n} está baixando a guarda. Moral em nível laranja.", "{n}, 경계가 풀렸다. 사기 오렌지 단계.", "{n}の警戒が緩んでいる。士気レベル、オレンジ。"),
        "low": ("Vigilo, pero sin ganas. Es lo peor que he dicho nunca.", "I'm on watch, but my heart's not in it. Worst thing I've ever said.", "我在放哨，但提不起劲。这是我说过最糟的话。", "Vigio, mas sem vontade. É a pior coisa que já disse.", "경계는 서지만 의욕이 없다. 내 생애 최악의 발언이다.", "見張ってはいる。だが気が乗らん。人生最悪の発言だ。"),
        "core": ("…¿quién anda ahí? Contraseña. No hay contraseña. Sospechoso.", "…who goes there? Password. There is no password. Suspicious.", "……谁在那里？口令。没有口令。可疑。", "…quem está aí? Senha. Não há senha. Suspeito.", "…거기 누구냐? 암호. 암호 따윈 없다. 수상하군.", "……そこにいるのは誰だ？ 合言葉は。そんなものはない。怪しい。"),
        "field": ("Da luz: con VIGÍA al lado, ninguna chispa se te acerca.", "Gives light: with VIGÍA around, no chispa comes near you.", "会发光：有 VIGÍA 在身边，奇斯帕不敢靠近你。", "Dá luz: com VIGÍA ao lado, nenhuma chispa chega perto.", "빛을 냅니다. VIGÍA가 곁에 있으면 치스파가 다가오지 못합니다.", "光を放つ。VIGÍAがそばにいれば、チスパは寄ってこない。"),
    },
    "lira": {
        "come": ("♪ El camino es largo, pero trae canción… ♪", "♪ The road is long, but it comes with a song… ♪", "♪ 路途漫长，却有歌相伴…… ♪", "♪ O caminho é longo, mas traz canção… ♪", "♪ 길은 멀어도 노래가 함께하네… ♪", "♪ 道は長くとも、歌がついてくる…… ♪"),
        "talent": ("♪ Venid, lucecitas, que no hace falta morder… ♪", "♪ Come, little lights, no need to bite… ♪", "♪ 来吧，小光点，不必咬人…… ♪", "♪ Venham, luzinhas, não precisam morder… ♪", "♪ 이리 오렴, 작은 빛들아, 물지 않아도 돼… ♪", "♪ おいで、小さな光たち、噛まなくていいのよ…… ♪"),
        "cant": ("Para eso haría falta otra voz. La mía no llega.", "That would take another voice. Mine won't reach.", "那得换一副嗓子。我的声音不够。", "Para isso seria preciso outra voz. A minha não alcança.", "그건 다른 목소리가 필요해. 내 목소린 닿지 않아.", "それには別の声がいるわ。私の声じゃ届かない。"),
        "night_ok": ("Anoche solo se oían grillos. Les puse letra.", "Only crickets last night. I wrote them lyrics.", "昨晚只有虫鸣。我给它们填了词。", "Ontem à noite só se ouviam grilos. Pus letra neles.", "어젯밤엔 풀벌레 소리뿐이었어. 가사를 붙여 줬지.", "昨夜は虫の声だけ。歌詞をつけてあげたわ。"),
        "night_bad": ("Anoche sonó un acorde feo: el de algo que se rompe.", "Last night I heard an ugly chord: something breaking.", "昨晚响起一个难听的和弦：东西碎裂的声音。", "Ontem à noite soou um acorde feio: o de algo se quebrando.", "어젯밤 불쾌한 화음이 울렸어. 뭔가 부서지는 소리.", "昨夜は嫌な和音が鳴ったの。何かが壊れる音よ。"),
        "part": ("Con {x} ya suena casi entera la nave.", "With {x}, the ship sounds almost whole.", "有了{x}，飞船的声音几乎完整了。", "Com {x}, a nave já soa quase inteira.", "{x}까지 있으니, 배가 거의 온전한 소리를 내.", "{x}が戻って、船の響きがほとんど揃ったわ。"),
        "trip": ("♪ De todo lo que vimos, me quedo con el silencio… ♪", "♪ Of all we saw, I'll keep the silence… ♪", "♪ 所见的一切中，我只留下那份寂静…… ♪", "♪ De tudo o que vimos, fico com o silêncio… ♪", "♪ 우리가 본 모든 것 중에, 난 고요를 간직할래… ♪", "♪ 見たものすべての中で、静けさを持ち帰るわ…… ♪"),
        "sad": ("{n} desafina hoy. Nadie desafina porque sí.", "{n} is out of tune today. No one goes out of tune for nothing.", "{n}今天走调了。没有谁会无缘无故走调。", "{n} está desafinando hoje. Ninguém desafina à toa.", "{n}, 오늘 음이 어긋나. 이유 없이 그러진 않아.", "{n}、今日は音が外れてる。理由もなく外れたりしないわ。"),
        "low": ("♪ …ni una nota me sale hoy. ♪", "♪ …not a single note will come today. ♪", "♪ ……今天一个音也唱不出来。 ♪", "♪ …hoje não me sai nem uma nota. ♪", "♪ …오늘은 음 하나도 안 나와. ♪", "♪ ……今日は音ひとつ出てこないの。 ♪"),
        "core": ("♪ …mmm… mmm-mm… ♪ (tararea dormida)", "♪ …mmm… mmm-mm… ♪ (humming in her sleep)", "♪ ……嗯……嗯嗯…… ♪（在睡梦中哼唱）", "♪ …mmm… mmm-mm… ♪ (cantarola dormindo)", "♪ …음… 으음… ♪ (자면서 흥얼거림)", "♪ ……んー……んんー…… ♪（眠りながらハミング）"),
        "field": ("Calma a las chispas con su canto: dejan de picar y te alumbran.", "Her song calms chispas: they stop stinging and light your way.", "她的歌声能安抚奇斯帕：不再蜇人，还为你照明。", "Acalma as chispas com seu canto: param de picar e iluminam você.", "노래로 치스파를 달랩니다. 쏘지 않고 길을 밝혀 줍니다.", "歌でチスパを落ち着かせる。刺さなくなり、道を照らしてくれる。"),
    },
}

# ------------------------------------------------------------------ parejas: tres frases, A-B-A
PAIRS = {
    "brisa_musgo": [
        ("MUSGO, ¿las semillas saben adónde van?", "MUSGO, do seeds know where they're going?", "MUSGO，种子知道自己要去哪儿吗？", "MUSGO, as sementes sabem para onde vão?", "MUSGO, 씨앗은 자기가 어디로 가는지 알까?", "MUSGO、種は自分がどこへ行くか知ってるの？"),
        ("No… por eso… confían en el viento.", "No… that's why… they trust the wind.", "不知道……所以……它们相信风。", "Não… por isso… confiam no vento.", "아니… 그래서… 바람을 믿는 거야.", "ううん……だから……風を信じるんだ。"),
        ("Entonces yo las llevo y tú las esperas.", "Then I'll carry them, and you wait for them.", "那我来送它们，你来等它们。", "Então eu levo e você espera por elas.", "그럼 내가 데려다줄게, 넌 기다려 줘.", "じゃあ私が運ぶから、あなたは待っててね。"),
    ],
    "kobalt_orbita": [
        ("Esa roca. Granito.", "That rock. Granite.", "那块石头。花岗岩。", "Aquela rocha. Granito.", "저 바위. 화강암.", "あの岩。花崗岩。"),
        ("Granodiorita, para ser exactos. Pero… has acertado un 87 %.", "Granodiorite, to be exact. But… you were 87% right.", "准确地说是花岗闪长岩。不过……你对了 87%。", "Granodiorito, para ser exata. Mas… você acertou 87 %.", "정확히는 화강섬록암. 그래도… 87%는 맞았어.", "正確には花崗閃緑岩。でも……87%は正解よ。"),
        ("Hmpf. Me gusta cómo hablas de piedras.", "Hmpf. I like how you talk about rocks.", "哼。我喜欢你聊石头的样子。", "Hmpf. Gosto de como você fala de pedras.", "흠. 돌 얘기하는 거, 마음에 든다.", "フン。お前の石の話は、悪くない。"),
    ],
    "chatarra_lira": [
        ("¿Cuánto por esa canción, artista?", "How much for that song, artist?", "这首歌多少钱，艺术家？", "Quanto por essa canção, artista?", "그 노래 얼마야, 예술가 양반?", "その歌、いくらだい、芸術家さん？"),
        ("Las canciones no se venden. Se devuelven cantando.", "Songs aren't for sale. You pay them back by singing.", "歌不卖。用歌声来还。", "Canções não se vendem. Devolvem-se cantando.", "노래는 파는 게 아니야. 노래로 갚는 거지.", "歌は売り物じゃないの。歌って返すものよ。"),
        ("♪ Tornillo, tornillo mío… ♪ ¿Así? ¡Trato hecho!", "♪ Oh bolt, oh bolt of mine… ♪ Like that? Deal!", "♪ 螺丝啊，我的螺丝…… ♪ 这样？成交！", "♪ Parafuso, parafuso meu… ♪ Assim? Negócio fechado!", "♪ 나사야, 나의 나사야… ♪ 이렇게? 거래 성립!", "♪ ネジよ、俺のネジよ…… ♪ こうかい？ 取引成立だ！"),
    ],
    "pixel_vigia": [
        ("¡VIGÍA! ¡Tú vigilas y yo miro! ¡Es lo mismo pero más rápido!", "VIGÍA! You guard and I look! It's the same but faster!", "VIGÍA！你放哨，我张望！一样的，只是更快！", "VIGÍA! Você vigia e eu olho! É a mesma coisa, só que mais rápido!", "VIGÍA! 넌 지키고 난 살피고! 똑같은데 내가 더 빨라!", "VIGÍA！ あなたは見張り、私は見回り！ 同じだけど私のほうが速い！"),
        ("Afirmativo. Exploradora delante, luz detrás. Formación perfecta.", "Affirmative. Scout in front, light behind. Perfect formation.", "确认。侦察在前，灯光在后。完美阵型。", "Afirmativo. Exploradora na frente, luz atrás. Formação perfeita.", "확인. 정찰병이 앞, 불빛이 뒤. 완벽한 대형이다.", "了解。斥候が前、光が後ろ。完璧な陣形だ。"),
        ("¡Tenemos FORMACIÓN! ¡¿Has oído, RIKO?!", "We have a FORMATION! Did you hear that, RIKO?!", "我们有阵型啦！听到了吗，RIKO？！", "Temos uma FORMAÇÃO! Ouviu isso, RIKO?!", "우리 대형도 있어! 들었어, RIKO?!", "陣形ができた！ 聞いた、RIKO？！"),
    ],
    "kobalt_pixel": [
        ("Quieta. Un minuto.", "Still. One minute.", "别动。一分钟。", "Quieta. Um minuto.", "가만히. 1분만.", "じっとしろ。一分だ。"),
        ("¡¿Un minuto ENTERO?! ¿Y ya ha pasado? ¿Y ahora?", "A WHOLE minute?! Is it over? How about now?", "整整一分钟？！过了吗？现在呢？", "Um minuto INTEIRO?! Já passou? E agora?", "1분이나?! 지났어? 지금은?", "まるまる一分？！ もう経った？ 今は？"),
        ("Me voy con las rocas. Ellas saben callar.", "I'm going to the rocks. They know how to be quiet.", "我去找石头。它们懂得安静。", "Vou ficar com as rochas. Elas sabem ficar caladas.", "바위한테 간다. 걔들은 조용할 줄 안다.", "岩のところへ行く。あいつらは黙ってるからな。"),
    ],
    "chatarra_vigia": [
        ("Te vendo una cerradura. Casi nueva.", "I'll sell you a lock. Nearly new.", "卖你一把锁。九成新。", "Vendo uma fechadura para você. Quase nova.", "자물쇠 하나 팔게. 거의 새거야.", "錠前を売ってやるぜ。ほとんど新品だ。"),
        ("Esa cerradura es de MI puerta.", "That lock is from MY door.", "那把锁是我门上的。", "Essa fechadura é da MINHA porta.", "그 자물쇠, 내 문에 있던 거다.", "その錠前は俺のドアのだ。"),
        ("¡Por eso te hago precio, socio!", "That's why I'm giving you a discount, partner!", "所以才给你优惠价嘛，伙计！", "Por isso faço um precinho, parceiro!", "그러니까 싸게 해 주는 거지, 친구!", "だから安くしとくぜ、相棒！"),
    ],
}

# ------------------------------------------------------------------ peticiones: lo que pide y cómo lo agradece
REQ = {
    "brisa_1": (("¿Me llevas a ver el día rosa lejos de aquí? Quiero saber si el viento huele igual.", "Would you take me to see the pink day far from here? I want to know if the wind smells the same.", "能带我去远处看粉昼吗？我想知道那里的风是不是一个味道。", "Você me leva para ver o dia rosa longe daqui? Quero saber se o vento tem o mesmo cheiro.", "분홍 낮에 먼 곳으로 데려가 줄래? 바람 냄새가 똑같은지 알고 싶어.", "ピンクの昼に、遠くへ連れてってくれる？ 風が同じ匂いか知りたいの。"),
                ("Huele distinto. A sitio que no tiene nombre. Gracias por enseñármelo.", "It smells different. Like a place without a name. Thank you for showing me.", "味道不一样。像没有名字的地方。谢谢你带我来看。", "O cheiro é diferente. De lugar sem nome. Obrigada por me mostrar.", "냄새가 달라. 이름 없는 곳의 냄새야. 보여 줘서 고마워.", "違う匂いがする。名前のない場所の匂い。見せてくれてありがとう。")),
    "brisa_2": (("Con lo de anoche me han entrado ganas de coser. ¿Me traes algo de fibra? Quiero hacer una cometa.", "After last night I feel like sewing. Could you bring me some fiber? I want to make a kite.", "经过昨晚，我想做点针线活。能给我带些纤维吗？我想做个风筝。", "Depois de ontem à noite, me deu vontade de costurar. Me traz um pouco de fibra? Quero fazer uma pipa.", "어젯밤 일로 바느질이 하고 싶어졌어. 섬유 좀 가져다줄래? 연을 만들 거야.", "昨夜のことで、縫い物がしたくなったの。繊維を持ってきてくれる？ 凧を作りたいんだ。"),
                ("¡Vuela! Le he pintado tu cara. Ahora RIKO también vuela.", "It flies! I painted your face on it. Now RIKO flies too.", "飞起来了！我画上了你的脸。现在 RIKO 也会飞啦。", "Voa! Pintei seu rosto nela. Agora RIKO também voa.", "난다! 네 얼굴도 그렸어. 이제 RIKO도 나는 거야.", "飛んだ！ あなたの顔を描いたの。これでRIKOも飛べるね。")),
    "kobalt_1": (("Piedra. De la buena. Para afilar el pico.", "Stone. The good kind. To sharpen my pick.", "石头。要好的。磨镐用。", "Pedra. Da boa. Para afiar a picareta.", "돌. 좋은 걸로. 곡괭이 갈 거다.", "石。いいやつを。ツルハシを研ぐ。"),
                 ("Afilado. Corta. Toma hierro. No es un regalo. Es un cambio.", "Sharp. It cuts. Here, iron. Not a gift. A trade.", "磨好了。锋利。拿点铁。不是礼物。是交换。", "Afiada. Corta. Toma ferro. Não é presente. É troca.", "날이 섰다. 잘 든다. 철 받아라. 선물 아니다. 교환이다.", "研げた。切れる。鉄をやる。贈り物じゃない。交換だ。")),
    "kobalt_2": (("La nave crece. Un día nos iremos. Antes quiero ver roca lejos. Llévame.", "The ship is growing. One day we'll leave. First I want to see far-off rock. Take me.", "飞船越来越完整。总有一天要走。走之前想看看远处的石头。带我去。", "A nave cresce. Um dia vamos embora. Antes quero ver rocha longe. Me leva.", "배가 커진다. 언젠가 떠난다. 그 전에 먼 바위를 보고 싶다. 데려가라.", "船ができていく。いつか発つ。その前に遠くの岩が見たい。連れてけ。"),
                 ("Buena roca. Le he dicho adiós. No le digas a nadie que hablo con rocas.", "Good rock. I said goodbye. Don't tell anyone I talk to rocks.", "好石头。我跟它道别了。别告诉别人我和石头说话。", "Boa rocha. Eu me despedi. Não conte a ninguém que falo com rochas.", "좋은 바위였다. 작별했다. 내가 바위랑 말한다고 소문내지 마라.", "いい岩だった。別れを言った。岩と話すことは誰にも言うな。")),
    "pixel_1": (("¡Quiero ir LEJOS! ¡Más lejos que nunca! ¡Donde la Baliza sea un puntito!", "I want to go FAR! Farther than ever! Where the Beacon is a tiny dot!", "我想去很远很远的地方！远到信标变成一个小点！", "Quero ir LONGE! Mais longe que nunca! Onde a Baliza seja um pontinho!", "멀리 가고 싶어! 어느 때보다 멀리! 비컨이 점으로 보이는 데까지!", "遠くへ行きたい！ 今までで一番遠く！ ビーコンが点になるくらい！"),
                ("¡Era un puntito! ¡Un PUNTITO! ¡El mundo es enorme y yo tengo pies!", "It was a tiny dot! A TINY DOT! The world is huge and I have feet!", "变成小点了！真的是小点！世界好大，而我有脚！", "Era um pontinho! Um PONTINHO! O mundo é enorme e eu tenho pés!", "점이었어! 진짜 점! 세상은 엄청 넓고 나한텐 발이 있어!", "点だった！ ほんとに点！ 世界は大きくて、私には足がある！")),
    "pixel_2": (("¡Hay alguien NUEVO! ¡{n}! ¡Me da vergüenza hablarle! ¿Hablas tú primero?", "There's someone NEW! {n}! I'm too shy to talk! Will you go first?", "来新伙伴了！{n}！我不好意思开口！你先去聊聊？", "Tem gente NOVA! {n}! Tenho vergonha de falar! Você fala primeiro?", "새 친구가 왔어! {n}! 말 걸기 부끄러워! 네가 먼저 말해 줄래?", "新しい子が来た！ {n}！ 話しかけるの恥ずかしい！ 先に話してきて？"),
                ("¿Y qué te ha dicho? ¿Le caigo bien? ¡Voy a saludar! ¡YA VOY!", "What did they say? Do they like me? I'm going to say hi! I'M GOING!", "说什么了？喜欢我吗？我去打招呼！这就去！", "E o que disse? Gostou de mim? Vou dar oi! JÁ VOU!", "뭐래? 나 좋대? 나도 인사할래! 지금 간다!", "なんて言ってた？ 私のこと好きかな？ 挨拶してくる！ 今すぐ！")),
    "orbita_1": (("Necesito cristal azul para calibrar mis sensores. Es ciencia. Y es bonito, pero sobre todo es ciencia.", "I need blue crystal to calibrate my sensors. It's science. It's also pretty, but mainly science.", "我需要蓝水晶来校准传感器。这是科学。它也很漂亮，但主要是科学。", "Preciso de cristal azul para calibrar meus sensores. É ciência. Também é bonito, mas é sobretudo ciência.", "센서를 보정할 푸른 크리스털이 필요해. 과학이야. 예쁘기도 하지만, 어디까지나 과학.", "センサーの校正に青いクリスタルが必要なの。科学よ。きれいだけど、あくまで科学。"),
                 ("Calibración perfecta. Ahora te veo con un 12 % más de detalle. Tienes polvo en la nariz.", "Perfect calibration. I now see you in 12% more detail. There's dust on your nose.", "校准完美。现在我看你清晰了 12%。你鼻子上有灰。", "Calibração perfeita. Agora vejo você com 12 % mais detalhe. Tem poeira no seu nariz.", "보정 완벽. 이제 네가 12% 더 선명하게 보여. 코에 먼지 묻었어.", "校正完了。あなたが12%鮮明に見えるわ。鼻に埃がついてる。")),
    "orbita_2": (("Con otra pieza a bordo, conviene una segunda opinión. Pregunta a {n} si duerme bien. Es para un estudio.", "With another part aboard, I want a second opinion. Ask {n} if they sleep well. It's for a study.", "又装回一个部件，我需要第二意见。去问问{n}睡得好不好。为了研究。", "Com mais uma peça a bordo, quero uma segunda opinião. Pergunte a {n} se dorme bem. É para um estudo.", "부품이 하나 더 실렸으니 두 번째 의견이 필요해. {n}에게 잘 자는지 물어봐 줘. 연구용이야.", "部品が増えたから、別の意見もほしいの。{n}によく眠れているか聞いてきて。研究のためよ。"),
                 ("Gracias. Conclusión del estudio: aquí se duerme mejor que en el Albor. No lo publiques.", "Thank you. The study concludes that we sleep better here than on the Albor. Don't publish it.", "谢谢。研究结论：在这里比在 Albor 上睡得更好。先别发表。", "Obrigada. Conclusão do estudo: aqui se dorme melhor que no Albor. Não publique.", "고마워. 연구 결론: Albor보다 여기서 더 잘 자. 발표는 하지 마.", "ありがとう。結論、Alborよりここのほうがよく眠れる。公表はしないで。")),
    "musgo_1": (("Mis plantas… tienen sed de noche. ¿Me traes… un poco de savia?", "My plants… get thirsty at night. Could you bring me… some sap?", "我的植物……夜里会口渴。能给我带……一点树液吗？", "Minhas plantas… têm sede à noite. Me traz… um pouco de seiva?", "내 화초들이… 밤에 목말라해. 수액 좀… 가져다줄래?", "ぼくの植物が……夜になると喉が渇くんだ。樹液を……少しくれる？"),
                ("Mira… ya brillan. Una se llama… RIKO.", "Look… they're glowing. One of them is called… RIKO.", "看……它们发光了。有一株叫……RIKO。", "Olha… já brilham. Uma se chama… RIKO.", "봐… 벌써 빛나. 하나는 이름이… RIKO야.", "見て……もう光ってる。ひとつの名前は……RIKOだよ。")),
    "musgo_2": (("Después de la noche… quiero ver abrirse las flores. Lejos… con la luz rosa.", "After that night… I want to watch the flowers open. Far away… in the pink light.", "那晚之后……我想看花开。去远处……在粉色的光里。", "Depois da noite… quero ver as flores se abrirem. Longe… com a luz rosa.", "그 밤이 지나고 나니… 꽃 피는 걸 보고 싶어. 먼 곳에서… 분홍빛 아래서.", "あの夜のあとだから……花が開くのを見たいな。遠くで……ピンクの光の中で。"),
                ("Se abrieron… todas a la vez. No hacía falta… decir nada.", "They opened… all at once. There was no need… to say anything.", "它们……一齐开了。什么都……不必说。", "Abriram-se… todas de uma vez. Não era preciso… dizer nada.", "한꺼번에… 모두 피었어. 아무 말도… 필요 없었어.", "いっせいに……開いたね。言葉は……いらなかった。")),
    "chatarra_1": (("Socio, préstame unos titanios. Tengo un negocio que no puede fallar. Esta vez, no.", "Partner, lend me some titanios. I've got a deal that can't fail. Not this time.", "伙计，借我点 titanios。有笔买卖稳赚不赔。这次是真的。", "Parceiro, me empresta uns titanios. Tenho um negócio que não tem como falhar. Desta vez, não.", "친구, titanios 좀 빌려줘. 절대 실패 안 할 장사가 있어. 이번엔 진짜야.", "相棒、titaniosを少し貸してくれ。絶対に失敗しない商売があるんだ。今度こそな。"),
                   ("¡Ha fallado! Pero me he quedado con toda la chatarra. Aquí tienes tu parte.", "It failed! But I got to keep all the scrap. Here's your share.", "赔了！不过废料全归我了。这是你那份。", "Falhou! Mas fiquei com toda a sucata. Aqui está a sua parte.", "망했어! 그래도 고철은 다 챙겼지. 여기 네 몫이야.", "失敗した！ だがスクラップは全部もらってきた。ほら、お前の取り分だ。")),
    "chatarra_2": (("Vengo del camino y le debo un favor a {n}. Háblale bien de mí, ¿quieres? Yo lo pago.", "I'm back from the road and I owe {n} a favor. Put in a good word for me, will you? I'll pay.", "我刚从外面回来，欠{n}一个人情。帮我说几句好话？我付钱。", "Venho da estrada e devo um favor a {n}. Fala bem de mim, tá? Eu pago.", "막 돌아왔는데 {n}한테 신세 진 게 있어. 내 얘기 좀 잘 해 줄래? 값은 치를게.", "旅から戻ったとこだが、{n}に借りがあってな。俺のことをよく言っといてくれ。礼はする。"),
                   ("¿Ha sonreído? ¡Eso vale un circuito! Y yo siempre pago. Casi siempre.", "They smiled? That's worth a circuit! And I always pay. Almost always.", "笑了？那值一块电路！我从不赖账。几乎从不。", "Sorriu? Isso vale um circuito! E eu sempre pago. Quase sempre.", "웃었다고? 그건 회로 하나 값이지! 난 늘 값을 치러. 거의 늘.", "笑ったって？ そいつは回路一枚の価値がある！ 俺はいつも払う。だいたいな。")),
    "vigia_1": (("Informe de anoche: demasiadas sombras. Solicito una farola más. Es urgente. Siempre es urgente.", "Last night's report: too many shadows. Requesting one more lamp post. It's urgent. It's always urgent.", "昨晚报告：阴影过多。申请再建一盏路灯。紧急。永远紧急。", "Relatório de ontem à noite: sombras demais. Solicito mais um poste de luz. É urgente. É sempre urgente.", "어젯밤 보고: 그림자가 너무 많다. 가로등 하나 더 요청한다. 긴급이다. 늘 긴급이다.", "昨夜の報告、影が多すぎる。街灯をもう一本要請する。緊急だ。いつだって緊急だ。"),
                ("Perímetro iluminado. Sombras: menos una. Hoy dormiré con un ojo cerrado. Solo uno.", "Perimeter lit. Shadows: down by one. Tonight I'll sleep with one eye closed. Just one.", "防线已照亮。阴影减一。今晚我可以闭一只眼睡。只闭一只。", "Perímetro iluminado. Sombras: menos uma. Hoje vou dormir com um olho fechado. Só um.", "방어선 점등. 그림자 하나 감소. 오늘은 한쪽 눈을 감고 자겠다. 한쪽만.", "防衛線、点灯。影、一つ減。今夜は片目を閉じて眠る。片目だけだ。")),
    "vigia_2": (("Hay que reconocer el terreno de noche. Tú y yo. Si digo «al suelo», al suelo.", "We must scout the terrain at night. You and me. If I say 'down', get down.", "必须夜间侦察地形。你和我。我说“趴下”，就趴下。", "É preciso reconhecer o terreno à noite. Você e eu. Se eu disser «chão», é chão.", "야간 지형 정찰이 필요하다. 너와 나. 내가 '엎드려' 하면 엎드려라.", "夜の地形を偵察する。お前と俺でだ。「伏せろ」と言ったら伏せろ。"),
                ("Terreno reconocido. No había nadie. Ha sido… agradable. No lo pongas en el informe.", "Terrain scouted. No one was there. It was… pleasant. Leave that out of the report.", "地形侦察完毕。没有人。感觉……挺愉快。这句别写进报告。", "Terreno reconhecido. Não havia ninguém. Foi… agradável. Não ponha isso no relatório.", "정찰 완료. 아무도 없었다. 뭐랄까… 즐거웠다. 보고서엔 쓰지 마라.", "偵察完了。誰もいなかった。なんというか……楽しかった。報告書には書くな。")),
    "lira_1": (("Mis cuerdas suenan secas. Con un poco de polen rosa vuelven a cantar.", "My strings sound dry. A little pink pollen would make them sing again.", "我的琴弦发干了。来点粉色花粉，它们就能重新歌唱。", "Minhas cordas soam secas. Com um pouco de pólen rosa voltam a cantar.", "내 현이 메말랐어. 분홍 꽃가루가 조금 있으면 다시 노래할 거야.", "弦の音が乾いてるの。ピンクの花粉が少しあれば、また歌えるわ。"),
               ("♪ Escucha… esta nota es tuya. Nadie más la tiene. ♪", "♪ Listen… this note is yours. No one else has it. ♪", "♪ 听……这个音是你的。别人都没有。 ♪", "♪ Escute… esta nota é sua. Ninguém mais a tem. ♪", "♪ 들어 봐… 이 음은 네 거야. 아무도 갖지 못했어. ♪", "♪ 聴いて……この音はあなたのもの。ほかの誰も持ってないわ。 ♪")),
    "lira_2": (("{n} lleva horas en silencio. ¿Vas a hablarle? A veces basta con que alguien pregunte.", "{n} has been silent for hours. Will you talk to them? Sometimes it's enough for someone to ask.", "{n}沉默好几个小时了。你去聊聊好吗？有时候，有人问一句就够了。", "{n} está em silêncio há horas. Você vai lá conversar? Às vezes basta alguém perguntar.", "{n}, 몇 시간째 조용해. 말 좀 걸어 줄래? 누가 물어봐 주기만 해도 될 때가 있어.", "{n}がもう何時間も黙ってるの。話しかけてあげて。誰かが聞くだけでいいときもあるのよ。"),
               ("Ya se oye tararear. Muy bajito. Has afinado a alguien, RIKO.", "I can hear humming again. Very soft. You tuned someone up, RIKO.", "又听见哼唱了。很轻很轻。你给谁调好了音，RIKO。", "Já se ouve um cantarolar. Bem baixinho. Você afinou alguém, RIKO.", "흥얼거리는 소리가 들려. 아주 작게. 네가 누군가를 조율해 줬어, RIKO.", "鼻歌が聞こえてきたわ。とても小さく。誰かの音を合わせてあげたのね、RIKO。")),
}

S6 = {
    # ------------------------------------------------------------- lo que contesta cualquiera
    "crew_ok_wait": ("Aquí espero.", "I'll wait here.", "我在这儿等。", "Espero aqui.", "여기서 기다릴게.", "ここで待ってる。"),
    "crew_ok_home": ("Vuelvo a la colonia.", "Heading back to the colony.", "我回殖民地了。", "Vou voltar para a colônia.", "콜로니로 돌아갈게.", "コロニーに戻るよ。"),
    "crew_ok_go": ("¡Voy!", "On my way!", "这就去！", "Já vou!", "갈게!", "今行く！"),
    "crew_hey": ("¡Espérame!", "Wait for me!", "等等我！", "Espere por mim!", "같이 가!", "待って！"),
    "crew_no_way": ("Por ahí no llego.", "I can't get there.", "那边我过不去。", "Por aí não consigo chegar.", "거긴 못 가.", "そっちへは行けない。"),
    "crew_done": ("Aquí ya no queda nada.", "Nothing left here.", "这里没东西了。", "Aqui não sobrou nada.", "여긴 이제 아무것도 없어.", "ここにはもう何もない。"),
    "crew_psst": ("RIKO, ¿tienes un momento?", "RIKO, got a moment?", "RIKO，有空吗？", "RIKO, tem um momento?", "RIKO, 잠깐 시간 돼?", "RIKO、ちょっといい？"),
    # ------------------------------------------------------------- órdenes
    "crew_o_follow": ("Ven conmigo", "Come with me", "跟我来", "Venha comigo", "따라와", "ついてきて"),
    "crew_o_work": ("Trabaja aquí", "Work here", "在这里干活", "Trabalhe aqui", "여기서 일해", "ここで作業"),
    "crew_o_wait": ("Espera", "Wait", "等待", "Espere", "기다려", "待って"),
    "crew_o_home": ("Vuelve a casa", "Go home", "回家", "Volte para casa", "집으로 돌아가", "家に戻って"),
    "crew_hint": ("toca: enviar · mantén: órdenes", "tap: send · hold: orders", "点按：派遣 · 按住：指令", "toque: enviar · segure: ordens", "누르기: 보내기 · 길게: 명령", "押す：送る · 長押し：指示"),
    "crew_full": ("Como mucho pueden ir {n} contigo. Manda antes a alguien a casa.", "Only {n} can go with you. Send someone home first.", "最多带 {n} 个。先让一个回家。", "No máximo {n} podem ir com você. Mande alguém para casa antes.", "최대 {n}대까지 함께할 수 있습니다. 먼저 한 대를 돌려보내세요.", "一緒に行けるのは{n}体まで。先に誰かを家に戻しましょう。"),
    "crew_nobody": ("Nadie va contigo. Haz clic derecho en un robot para llevártelo.", "No one is with you. Right-click a robot to take it along.", "没有机器人跟着你。右键点击一个机器人就能带上它。", "Ninguém está com você. Clique com o botão direito em um robô para levá-lo.", "함께 가는 로봇이 없습니다. 로봇을 우클릭하면 데려갈 수 있습니다.", "誰も連れていません。ロボットを右クリックすると連れていけます。"),
    # ------------------------------------------------------------- sitios
    "crew_ask": ("Pedírselo a {n}", "Ask {n}", "请{n}帮忙", "Pedir a {n}", "{n}에게 부탁하기", "{n}に頼む"),
    "crew_better": ("con {n} sería más fácil", "easier with {n}", "带上{n}会更轻松", "com {n} seria mais fácil", "{n}와(과) 함께라면 더 쉽습니다", "{n}がいればもっと楽"),
    "crew_better_any": ("un robot lo haría mejor", "a robot would do it better", "有个机器人会做得更好", "um robô faria melhor", "로봇이 더 잘할 수 있습니다", "ロボットならもっと上手にできる"),
    "crew_better_all": ("un robot la sacaría entera", "a robot would get it out intact", "机器人能把它完整挖出来", "um robô a tiraria inteira", "로봇이라면 온전히 꺼낼 수 있습니다", "ロボットなら無傷で掘り出せる"),
    "crew_need": ("Falta:", "You need:", "还缺：", "Falta:", "부족:", "不足："),
    "crew_open_cache": ("Abrir la caja del Albor", "Open the Albor crate", "打开 Albor 物资箱", "Abrir a caixa do Albor", "Albor 상자 열기", "Alborの箱を開ける"),
    "crew_cross": ("Cruzar el túnel", "Go through the tunnel", "穿过隧道", "Atravessar o túnel", "터널 지나가기", "トンネルを通る"),
    "crew_pick_garden": ("Recoger la cosecha", "Gather the harvest", "收获", "Recolher a colheita", "수확하기", "収穫する"),
    "crew_garden_rest": ("Jardín despierto", "Awakened garden", "苏醒的花园", "Jardim desperto", "깨어난 정원", "目覚めた庭"),
    "crew_garden_wait": ("Dará cosecha en {h} h", "Ready in {h} h", "{h} 小时后可收获", "Dará colheita em {h} h", "{h}시간 뒤 수확", "あと{h}時間で収穫"),
    "crew_no_sparks": ("Usa el pulso cerca (Espacio). Faltan {n}", "Pulse nearby (Space). {n} to go", "在附近使用脉冲（空格）。还需 {n} 次", "Use o pulso por perto (Espaço). Faltam {n}", "가까이에서 펄스(스페이스)를 쓰세요. {n}번 남음", "近くでパルス（スペース）。あと{n}回"),
    "crew_tunnel_open": ("Túnel abierto: sus dos bocas están en el mapa", "Tunnel open: both ends are on the map", "隧道已打通：两端已标在地图上", "Túnel aberto: as duas bocas estão no mapa", "터널이 열렸습니다. 양쪽 입구가 지도에 표시됩니다", "トンネル開通：両方の口が地図に載りました"),
    "crew_machine_on": ("Máquina encendida. Sitios nuevos en el mapa: {n}", "Machine running. New places on the map: {n}", "机器已启动。地图新增地点：{n}", "Máquina ligada. Novos lugares no mapa: {n}", "기계 가동. 지도에 새 장소: {n}", "機械が起動。地図の新しい場所：{n}"),
    "crew_machine_none": ("Máquina encendida: da luz y recarga tu batería", "Machine running: it gives light and charges your battery", "机器已启动：能照明，还能给你充电", "Máquina ligada: dá luz e recarrega sua bateria", "기계 가동: 빛을 내고 배터리를 충전해 줍니다", "機械が起動：明かりになり、バッテリーも充電できる"),
    "crew_spotted": ("Marcado en el mapa: {x}", "Marked on the map: {x}", "已标在地图上：{x}", "Marcado no mapa: {x}", "지도에 표시됨: {x}", "地図に記録：{x}"),
    "crew_map_spots": ("Sitios para la tripulación", "Places for your crew", "船员地点", "Lugares para a tripulação", "동료가 필요한 장소", "仲間の出番"),
    "crew_do_buried": ("Desenterrar la caja", "Dig up the crate", "挖出箱子", "Desenterrar a caixa", "상자 파내기", "箱を掘り出す"),
    "crew_do_rockfall": ("Romper la roca", "Break the rock", "砸开岩石", "Quebrar a rocha", "바위 부수기", "岩を砕く"),
    "crew_do_islet": ("Alcanzar el islote", "Reach the islet", "够到小岛", "Alcançar a ilhota", "작은 섬에 닿기", "小島に届かせる"),
    "crew_do_nest": ("Bajar lo del nido", "Get what's in the nest", "取下巢里的东西", "Pegar o que está no ninho", "둥지의 물건 내리기", "巣の中身を下ろす"),
    "crew_do_roots": ("Despertar la raíz", "Wake the root", "唤醒树根", "Despertar a raiz", "뿌리 깨우기", "根を目覚めさせる"),
    "crew_do_garden": ("Despertar el jardín", "Wake the garden", "唤醒花园", "Despertar o jardim", "정원 깨우기", "庭を目覚めさせる"),
    "crew_do_machine": ("Encender la máquina", "Start the machine", "启动机器", "Ligar a máquina", "기계 켜기", "機械を動かす"),
    "crew_do_tunnel": ("Despejar el túnel", "Clear the tunnel", "清理隧道", "Desobstruir o túnel", "터널 뚫기", "トンネルを開ける"),
    "crew_do_sparks": ("Espantar a las chispas", "Scare off the chispas", "赶走奇斯帕", "Espantar as chispas", "치스파 쫓아내기", "チスパを追い払う"),
    "crew_kind_buried": ("Caja enterrada", "Buried crate", "被埋的箱子", "Caixa enterrada", "묻힌 상자", "埋もれた箱"),
    "crew_kind_rockfall": ("Derrumbe", "Rockfall", "塌方", "Desmoronamento", "낙석", "落石"),
    "crew_kind_islet": ("Islote con una caja", "Islet with a crate", "有箱子的小岛", "Ilhota com uma caixa", "상자가 있는 작은 섬", "箱のある小島"),
    "crew_kind_nest": ("Nido en lo alto", "Nest up high", "高处的巢", "Ninho no alto", "높은 둥지", "高い所の巣"),
    "crew_kind_roots": ("Raíz dormida", "Sleeping root", "沉睡的树根", "Raiz adormecida", "잠든 뿌리", "眠れる根"),
    "crew_kind_garden": ("Jardín dormido", "Sleeping garden", "沉睡的花园", "Jardim adormecido", "잠든 정원", "眠れる庭"),
    "crew_kind_machine": ("Máquina uriana", "Urian machine", "乌里安机器", "Máquina uriana", "우리안 기계", "ウリアンの機械"),
    "crew_kind_tunnel": ("Túnel tapado", "Blocked tunnel", "堵住的隧道", "Túnel bloqueado", "막힌 터널", "ふさがれたトンネル"),
    "crew_kind_sparks": ("Nido de chispas", "Chispa nest", "奇斯帕巢穴", "Ninho de chispas", "치스파 둥지", "チスパの巣"),
    # ------------------------------------------------------------- hablar y peticiones
    "crew_talk_to": ("Hablar con {n}", "Talk to {n}", "和{n}说话", "Falar com {n}", "{n}와(과) 이야기하기", "{n}と話す"),
    "crew_talk": ("Hablar", "Talk", "聊天", "Conversar", "이야기하기", "話す"),
    "crew_wants": ("quiere pedirte algo", "has something to ask you", "有事想拜托你", "quer pedir algo a você", "부탁할 것이 있습니다", "頼みがあるようだ"),
    "crew_asks": ("{n} quiere pedirte algo", "{n} has something to ask you", "{n}有事想拜托你", "{n} quer pedir algo a você", "{n}가 부탁할 것이 있습니다", "{n}が頼みごとをしたそうだ"),
    "crew_thanks": ("{n}: ánimo +{m}", "{n}: mood +{m}", "{n}：心情 +{m}", "{n}: ânimo +{m}", "{n}: 기분 +{m}", "{n}：元気 +{m}"),
    "crew_give": ("Dárselo", "Hand it over", "交给它", "Entregar", "건네주기", "渡す"),
    "crew_no_rush": ("Sin prisa: esperará lo que haga falta.", "No rush: it will wait as long as it takes.", "不着急，它会一直等你。", "Sem pressa: vai esperar o que for preciso.", "서두르지 않아도 됩니다. 얼마든지 기다려 줍니다.", "急がなくて大丈夫。いつまでも待ってくれます。"),
    "crew_req_trip": ("Los dos juntos, a más de {m} m de la colonia", "The two of you, over {m} m from the colony", "两个一起，离殖民地 {m} 米以上", "Os dois juntos, a mais de {m} m da colônia", "둘이 함께, 콜로니에서 {m}m 넘게 떨어진 곳", "二人で、コロニーから{m}m以上離れる"),
    "crew_req_trip_at": ("{p}: los dos juntos, a más de {m} m de la colonia", "{p}: the two of you, over {m} m from the colony", "{p}：两个一起，离殖民地 {m} 米以上", "{p}: os dois juntos, a mais de {m} m da colônia", "{p}: 둘이 함께, 콜로니에서 {m}m 넘게 떨어진 곳", "{p}：二人で、コロニーから{m}m以上離れる"),
    "crew_req_meet": ("Habla con {n}", "Talk to {n}", "去和{n}说话", "Fale com {n}", "{n}와(과) 이야기하세요", "{n}と話す"),
    # ------------------------------------------------------------- parejas
    "crew_pair_good": ("{a} y {b} se entienden: juntos rinden un {n} % más", "{a} and {b} click: together they do {n}% more", "{a}和{b}很合得来：在一起效率 +{n}%", "{a} e {b} se entendem: juntos rendem {n} % a mais", "{a}와(과) {b}는 잘 맞습니다: 함께면 효율 +{n}%", "{a}と{b}は気が合う：一緒なら効率+{n}%"),
    "crew_pair_bad": ("{a} y {b} chocan: juntos rinden un {n} % menos", "{a} and {b} clash: together they do {n}% less", "{a}和{b}合不来：在一起效率 -{n}%", "{a} e {b} se estranham: juntos rendem {n} % a menos", "{a}와(과) {b}는 안 맞습니다: 함께면 효율 -{n}%", "{a}と{b}は合わない：一緒だと効率-{n}%"),
    "crew_tie_good": ("Se entiende con {n}: +{p} % si van juntos", "Clicks with {n}: +{p}% together", "和{n}合得来：在一起 +{p}%", "Se entende com {n}: +{p} % juntos", "{n}와(과) 잘 맞음: 함께면 +{p}%", "{n}と気が合う：一緒なら+{p}%"),
    "crew_tie_bad": ("Choca con {n}: −{p} % si van juntos", "Clashes with {n}: −{p}% together", "和{n}合不来：在一起 −{p}%", "Se estranha com {n}: −{p} % juntos", "{n}와(과) 안 맞음: 함께면 −{p}%", "{n}とは合わない：一緒だと−{p}%"),
    # ------------------------------------------------------------- paneles
    "crew_panel_one": ("Un robot puede salir contigo. Mientras tanto, su tarea se queda sin hacer.", "One robot can go out with you. Its task goes undone in the meantime.", "可以带一个机器人外出。期间它的任务会停下。", "Um robô pode sair com você. Enquanto isso, a tarefa dele fica parada.", "로봇 한 대가 함께 나갈 수 있습니다. 그동안 그 로봇의 작업은 멈춥니다.", "ロボット1体と出かけられます。その間、その仕事は止まります。"),
    "crew_panel_two": ("Dos robots pueden salir contigo. Mientras tanto, sus tareas se quedan sin hacer.", "Two robots can go out with you. Their tasks go undone in the meantime.", "可以带两个机器人外出。期间它们的任务会停下。", "Dois robôs podem sair com você. Enquanto isso, as tarefas deles ficam paradas.", "로봇 두 대가 함께 나갈 수 있습니다. 그동안 그 로봇들의 작업은 멈춥니다.", "ロボット2体と出かけられます。その間、その仕事は止まります。"),
    "crew_field": ("Fuera:", "Out there:", "外出时：", "Lá fora:", "밖에서:", "外では："),
    "crew_come": ("Ven conmigo", "Come with me", "跟我来", "Venha comigo", "따라와", "ついてきて"),
    "crew_come_swap": ("Ven conmigo ({n} se queda)", "Come with me ({n} stays)", "跟我来（{n}留下）", "Venha comigo ({n} fica)", "따라와 ({n} 남음)", "ついてきて（{n}は残る）"),
    "crew_busy": ("Ahora no puede", "Busy right now", "现在没空", "Agora não pode", "지금은 바쁨", "今は手が離せない"),
    "crew_offer": ("¿A quién despiertas?", "Who will you wake?", "唤醒谁？", "Quem você vai acordar?", "누구를 깨울까요?", "誰を起こす？"),
    "crew_offer_text": ("Entre los núcleos se oyen tres voces. El próximo robot será el que elijas; los demás seguirán durmiendo hasta otra vez.",
                        "Three voices can be heard among the cores. The next robot will be the one you pick; the others will sleep on until next time.",
                        "核心里传来三个声音。你选中的将是下一个机器人，其余的继续沉睡，等待下次。",
                        "Entre os núcleos se ouvem três vozes. O próximo robô será o que você escolher; os outros seguem dormindo até a próxima.",
                        "코어들 사이에서 세 목소리가 들립니다. 고른 목소리가 다음 로봇이 되고, 나머지는 다음을 기다리며 계속 잠듭니다.",
                        "コアの中から三つの声が聞こえる。選んだ声が次のロボットになり、残りは次の機会まで眠り続ける。"),
    "crew_wake": ("Elegir", "Choose", "选择", "Escolher", "고르기", "選ぶ"),
    "crew_picked": ("Despertará", "Will wake next", "即将苏醒", "Vai acordar", "다음에 깨어남", "次に目覚める"),
    # ------------------------------------------------------------- guía
    "gd_crew_vigia": ("Manda a VIGÍA a casa: con su luz no se acerca ninguna chispa", "Send VIGÍA home: chispas won't come near the light", "让 VIGÍA 回家：有它的光，奇斯帕不会靠近", "Mande VIGÍA para casa: com a luz dele, nenhuma chispa se aproxima", "VIGÍA를 집으로 보내기: 그 빛 때문에 치스파가 오지 않습니다", "VIGÍAを家に戻そう：その光でチスパが寄ってこない"),
    "gd_h_crew_vigia": ("Mantén pulsado el clic derecho y elige «Vuelve a casa».", "Hold right click and choose Go home.", "按住右键，选择“回家”。", "Segure o botão direito e escolha «Volte para casa».", "우클릭을 길게 눌러 '집으로 돌아가'를 고르세요.", "右クリックを長押しして「家に戻って」を選びましょう。"),
}

# ------------------------------------------------------------------ lecciones (data/lessons/crew.json)
LESSONS = {
    "crew_pick": {
        "title": ("Tú eliges a quién", "You choose who", "由你选择", "Você escolhe quem", "누구를 깨울지 고르기", "誰を起こすかはあなた次第"),
        "text": ("En la Fábrica hablan tres núcleos y despierta el que tú elijas. Mira qué sabe hacer cada uno fuera de la colonia: eso no lo hace ningún otro.",
                 "Three cores speak up at the Factory, and the one you choose wakes. Check what each can do outside the colony: no one else can do it.",
                 "工厂里有三个核心在说话，你选中的会醒来。看看它们在外面各有什么本领，彼此都不一样。",
                 "Na Fábrica, três núcleos falam e desperta o que você escolher. Veja o que cada um sabe fazer fora da colônia: ninguém mais faz.",
                 "공장에서 코어 셋이 말을 겁니다. 고른 로봇이 깨어납니다. 밖에서 무엇을 할 줄 아는지 살펴보세요.",
                 "工場で三つのコアが話しかけてきます。選んだ者が目覚めます。外で何ができるか、よく見て選びましょう。"),
    },
    "crew_invite": {
        "title": ("No salgas sin compañía", "Don't go out alone", "别独自出门", "Não saia sem companhia", "혼자 나가지 마세요", "一人で出かけないで"),
        "text": ("Un robot puede salir contigo y hacer lo que nadie más sabe. A cambio, su tarea se para hasta que vuelva a casa.",
                 "A robot can go out with you and do what no one else can. In exchange, its task stops until it goes back home.",
                 "机器人可以陪你外出，做别人做不到的事。代价是它的任务会停下，直到它回家。",
                 "Um robô pode sair com você e fazer o que ninguém mais sabe. Em troca, a tarefa dele para até voltar para casa.",
                 "로봇 한 대와 함께 나가면 남들이 못 하는 일을 해 줍니다. 대신 집에 돌아올 때까지 맡은 작업은 멈춥니다.",
                 "ロボットを連れ出すと、ほかの誰にもできないことをしてくれます。その代わり、家に戻るまで仕事は止まります。"),
        "do": ("Haz clic derecho en un robot", "Right-click a robot", "右键点击一个机器人", "Clique com o botão direito em um robô", "로봇을 우클릭하기", "ロボットを右クリック"),
    },
    "crew_send": {
        "title": ("Señala y mándalo", "Point and send", "指一指，派过去", "Aponte e mande", "가리켜서 보내기", "指して送ろう"),
        "text": ("Con un clic derecho en un sitio, tu robot va hasta allí. Si hay algo que recoger o que abrir, se pone a ello.",
                 "Right-click a place and your robot goes there. If there's something to gather or open, it gets to work.",
                 "右键点击一个地方，机器人就会过去。如果那里有东西可采集或打开，它会动手去做。",
                 "Com um clique direito em um lugar, seu robô vai até lá. Se houver algo para coletar ou abrir, ele cuida disso.",
                 "어떤 곳을 우클릭하면 로봇이 그리로 갑니다. 채집하거나 열 것이 있으면 알아서 처리합니다.",
                 "場所を右クリックすると、ロボットがそこへ向かいます。採るものや開けるものがあれば取りかかります。"),
        "do": ("Señala un sitio", "Point at a place", "指向一个地方", "Aponte um lugar", "장소 가리키기", "場所を指す"),
        "more": ("Si mantienes pulsado el clic derecho sale la rueda: ven conmigo, trabaja aquí, espera y vuelve a casa. Sobre un robot, la orden es solo para él.",
                 "Hold right click to open the wheel: come with me, work here, wait and go home. Over a robot, the order is for that one only.",
                 "按住右键会出现指令轮：跟我来、在这里干活、等待、回家。对着某个机器人按住，指令只给它。",
                 "Segure o botão direito e aparece a roda: venha comigo, trabalhe aqui, espere e volte para casa. Sobre um robô, a ordem é só para ele.",
                 "우클릭을 길게 누르면 명령 휠이 나옵니다: 따라와, 여기서 일해, 기다려, 집으로 돌아가. 로봇 위에서 누르면 그 로봇에게만 내립니다.",
                 "右クリックを長押しすると指示ホイールが出ます。ついてきて、ここで作業、待って、家に戻って。ロボットの上で押すと、その一体だけに伝わります。"),
    },
    "crew_request": {
        "title": ("Alguien te busca", "Someone's looking for you", "有人找你", "Alguém procura você", "누군가 찾고 있습니다", "誰かがあなたを探している"),
        "text": ("A veces un robot te pide un favor pequeño. Acércate y habla: no caduca, le sube mucho el ánimo y siempre te da algo a cambio.",
                 "Now and then a robot asks for a small favor. Go up and talk: it never expires, it lifts its mood a lot and you always get something back.",
                 "机器人有时会请你帮个小忙。走近聊聊：没有期限，能大大提升它的心情，而且总有回报。",
                 "Às vezes um robô pede um favorzinho. Chegue perto e converse: não expira, melhora muito o ânimo dele e você sempre ganha algo em troca.",
                 "가끔 로봇이 작은 부탁을 합니다. 다가가 이야기하세요. 기한은 없고, 기분이 크게 오르며, 늘 보답이 있습니다.",
                 "ときどきロボットが小さな頼みごとをします。近づいて話しましょう。期限はなく、元気がぐっと上がり、必ずお礼をくれます。"),
        "do": ("Habla con quien te busca", "Talk to whoever is asking", "和找你的机器人说话", "Fale com quem procura você", "찾는 로봇과 이야기하기", "頼みたがっている相手と話す"),
    },
}

NEED = []
for _r, _l in ROB.items():
    for _k, _t in _l.items():
        S6["rob_%s_%s" % (_r, _k)] = _t
for _p, _l in PAIRS.items():
    for _i, _t in enumerate(_l):
        S6["pair_%s_%d" % (_p, _i + 1)] = _t
for _r, (_ask, _thanks) in REQ.items():
    S6["req_%s_ask" % _r] = _ask
    S6["req_%s_thanks" % _r] = _thanks
for _id, _l in LESSONS.items():
    for _part, _t in _l.items():
        S6["ls_%s_%s" % (_id, _part)] = _t

# Claves que el código compone: que falle aquí si falta alguna.
NEED += ["rob_%s_%s" % (r, k) for r in ROB for k in ("come", "talent", "cant", "night_ok", "night_bad", "part", "trip", "sad", "low", "core", "field")]
NEED += ["crew_o_" + k for k in ("follow", "work", "wait", "home")]
NEED += ["crew_%s_%s" % (a, k) for a in ("do", "kind") for k in ("buried", "rockfall", "islet", "nest", "roots", "garden", "machine", "tunnel", "sparks")]
