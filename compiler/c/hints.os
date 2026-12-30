# What the messages of the C compiler mean, for people who read them in
# their own language. Every text is there in the order of ORDER; %1, %2 …
# are what messages.os fills in.

import "../speak"

let ORDER = ["en", "ja", "zh", "ko", "es", "fr", "pt"]
let WORD = {
  en: "help: ", ja: "説明: ", zh: "说明: ", ko: "설명: ", es: "ayuda: ",
  fr: "aide : ", pt: "ajuda: "
}

let HINTS = {
  semicolon: [
    "a ; is missing at the end of the statement before this",
    "この直前の文の終わりに「;」がありません。「;」を付けてください",
    "前一条语句的末尾缺少分号 ; ，请补上",
    "바로 앞 문장의 끝에 세미콜론(;)이 빠졌습니다. ;를 붙이세요",
    "falta un ; al final de la instrucción anterior",
    "il manque un ; à la fin de l'instruction précédente",
    "falta um ; no fim da instrução anterior"
  ],
  close_paren: [
    "a ) is missing: every ( needs its own )",
    "「)」が足りません。「(」と「)」の数が合っているか確かめてください",
    "缺少 ) ：每个 ( 都要有对应的 )",
    ")가 부족합니다. (와 )의 개수가 맞는지 확인하세요",
    "falta un ): cada ( necesita su )",
    "il manque un ) : chaque ( doit avoir son )",
    "falta um ): cada ( precisa do seu )"
  ],
  close_bracket: [
    "a ] is missing: every [ needs its own ]",
    "「]」が足りません。「[」と「]」の数が合っているか確かめてください",
    "缺少 ] ：每个 [ 都要有对应的 ]",
    "]가 부족합니다. [와 ]의 개수가 맞는지 확인하세요",
    "falta un ]: cada [ necesita su ]",
    "il manque un ] : chaque [ doit avoir son ]",
    "falta um ]: cada [ precisa do seu ]"
  ],
  close_brace: [
    "a \} is missing: the program ends inside of \{ … \}",
    "「\}」が足りません。「\{」で始めた部分が閉じられないまま、プログラムが終わっています",
    "缺少 \} ：程序在 \{ … \} 里面就结束了",
    "\}가 부족합니다. \{로 시작한 부분이 닫히지 않은 채 프로그램이 끝났습니다",
    "falta una \}: el programa termina dentro de \{ … \}",
    "il manque une \} : le programme se termine à l'intérieur de \{ … \}",
    "falta uma \}: o programa termina dentro de \{ … \}"
  ],
  open_paren: [
    "after if, while, for and switch comes a ( … )",
    "if・while・for・switch のあとには、条件を「( … )」で囲んで書きます",
    "if、while、for、switch 后面要写 ( … )",
    "if, while, for, switch 뒤에는 조건을 ( … )로 묶어 씁니다",
    "después de if, while, for y switch va ( … )",
    "après if, while, for et switch, il faut ( … )",
    "depois de if, while, for e switch vem ( … )"
  ],
  expression: [
    "a value or a name is missing here",
    "ここに値や変数の名前が必要ですが、ありません。書きかけの式や、余分な記号がないか確かめてください",
    "这里缺少一个值或名字",
    "여기에 값이나 이름이 필요한데 없습니다. 쓰다 만 식이나 불필요한 기호가 없는지 확인하세요",
    "aquí falta un valor o un nombre",
    "il manque ici une valeur ou un nom",
    "aqui falta um valor ou um nome"
  ],
  identifier: [
    "a name should be here. Names start with a letter or _, and words of C such as int cannot be names",
    "ここには名前が必要です。名前は英字か _ で始めます。int などのCの言葉は名前に使えません",
    "这里应该是一个名字。名字以字母或 _ 开头，int 等C语言的关键字不能作名字",
    "여기에는 이름이 필요합니다. 이름은 영문자나 _로 시작하며, int 같은 C의 낱말은 이름으로 쓸 수 없습니다",
    "aquí debe ir un nombre. Los nombres empiezan por una letra o _, y palabras de C como int no pueden ser nombres",
    "il faut un nom ici. Un nom commence par une lettre ou _, et les mots du C comme int ne peuvent pas être des noms",
    "aqui deve vir um nome. Os nomes começam por uma letra ou _, e palavras de C como int não podem ser nomes"
  ],
  undeclared: [
    "'%1' was never declared. Check the spelling, or declare it before you use it, for example: int %1;",
    "「%1」という名前の変数は、まだ宣言されていません。つづりを確かめるか、使う前に「int %1;」のように宣言してください",
    "名字 '%1' 还没有声明。请检查拼写，或者在使用之前先声明，例如 int %1;",
    "'%1'라는 이름의 변수가 선언되지 않았습니다. 철자를 확인하거나, 쓰기 전에 int %1; 처럼 선언하세요",
    "'%1' no está declarado. Revisa la ortografía o decláralo antes de usarlo, por ejemplo: int %1;",
    "'%1' n'est pas déclaré. Vérifiez l'orthographe, ou déclarez-le avant de l'utiliser, par exemple : int %1;",
    "'%1' não foi declarado. Verifique a ortografia ou declare-o antes de usar, por exemplo: int %1;"
  ],
  undeclared_like: [
    "'%1' was never declared. Is it '%2'?",
    "「%1」という名前は宣言されていません。「%2」の打ちまちがいではありませんか",
    "名字 '%1' 没有声明。是不是想写 '%2'？",
    "'%1'라는 이름은 선언되지 않았습니다. '%2'를 잘못 쓴 것이 아닌가요?",
    "'%1' no está declarado. ¿Querías escribir '%2'?",
    "'%1' n'est pas déclaré. Vouliez-vous écrire '%2' ?",
    "'%1' não foi declarado. Queria escrever '%2'?"
  ],
  implicit_function: [
    "the function '%1' is not known here. Write the #include of the header that has it, or define it above this line",
    "「%1」という関数は、ここではまだ知られていません。その関数があるヘッダーを #include するか、この行より前で定義してください",
    "这里还不知道函数 '%1'。请用 #include 包含声明它的头文件，或者在这一行之前定义它",
    "'%1'라는 함수는 여기서 아직 알려지지 않았습니다. 그 함수가 있는 헤더를 #include 하거나, 이 줄보다 앞에서 정의하세요",
    "la función '%1' no se conoce aquí. Escribe el #include de su cabecera o defínela antes de esta línea",
    "la fonction '%1' n'est pas connue ici. Ajoutez le #include de son en-tête, ou définissez-la avant cette ligne",
    "a função '%1' não é conhecida aqui. Escreva o #include do cabeçalho que a tem, ou defina-a antes desta linha"
  ],
  unknown_type: [
    "there is no type called '%1'. Check the spelling, or define it first",
    "「%1」という型はありません。つづりを確かめるか、先に型を定義してください",
    "没有名为 '%1' 的类型。请检查拼写，或者先定义它",
    "'%1'라는 자료형은 없습니다. 철자를 확인하거나 먼저 정의하세요",
    "no hay ningún tipo llamado '%1'. Revisa la ortografía o defínelo antes",
    "il n'existe pas de type '%1'. Vérifiez l'orthographe, ou définissez-le d'abord",
    "não existe um tipo chamado '%1'. Verifique a ortografia ou defina-o antes"
  ],
  unknown_type_like: [
    "there is no type called '%1'. Is it '%2'?",
    "「%1」という型はありません。「%2」の打ちまちがいではありませんか",
    "没有名为 '%1' 的类型。是不是想写 '%2'？",
    "'%1'라는 자료형은 없습니다. '%2'를 잘못 쓴 것이 아닌가요?",
    "no hay ningún tipo llamado '%1'. ¿Querías escribir '%2'?",
    "il n'existe pas de type '%1'. Vouliez-vous écrire '%2' ?",
    "não existe um tipo chamado '%1'. Queria escrever '%2'?"
  ],
  no_file: [
    "there is no file '%1'. Check its name and its folder",
    "「%1」というファイルが見つかりません。名前と置き場所を確かめてください",
    "找不到文件 '%1'。请检查文件名和所在文件夹",
    "'%1' 파일을 찾을 수 없습니다. 이름과 위치를 확인하세요",
    "no existe el archivo '%1'. Revisa su nombre y su carpeta",
    "le fichier '%1' n'existe pas. Vérifiez son nom et son dossier",
    "não existe o ficheiro '%1'. Verifique o nome e a pasta"
  ],
  quote: [
    "the text is not closed: a %1 is missing at its end, in the same line",
    "文字が閉じられていません。同じ行の終わりに %1 を付けてください",
    "文字没有结束：同一行的末尾缺少 %1",
    "글자가 닫히지 않았습니다. 같은 줄의 끝에 %1를 붙이세요",
    "el texto no está cerrado: falta %1 al final, en la misma línea",
    "le texte n'est pas fermé : il manque %1 à la fin, sur la même ligne",
    "o texto não está fechado: falta %1 no fim, na mesma linha"
  ],
  comment: [
    "the comment is not closed: */ is missing",
    "コメントが閉じられていません。「*/」を付けてください",
    "注释没有结束：缺少 */",
    "주석이 닫히지 않았습니다. */를 붙이세요",
    "el comentario no está cerrado: falta */",
    "le commentaire n'est pas fermé : il manque */",
    "o comentário não está fechado: falta */"
  ],
  stray: [
    "'%1' is not a character of C programs. It may have been typed with another keyboard setting",
    "「%1」はCのプログラムでは使えない文字です。全角で入力していませんか。半角の文字に直してください",
    "'%1' 不是C程序可以使用的字符。是不是输入了全角字符？请改成半角字符",
    "'%1'는 C 프로그램에서 쓸 수 없는 글자입니다. 전각 문자로 입력하지 않았나요? 반각 문자로 고치세요",
    "'%1' no es un carácter de los programas en C. Quizá se escribió con otra configuración del teclado",
    "'%1' n'est pas un caractère des programmes en C. Il vient peut-être d'un autre réglage du clavier",
    "'%1' não é um caractere de programas em C. Talvez tenha sido escrito com outra configuração do teclado"
  ],
  suffix: [
    "letters cannot follow a number like this. A name cannot start with a digit",
    "数のすぐあとに、この文字は書けません。名前は数字で始めることはできません",
    "数字后面不能直接跟这些字母。名字不能以数字开头",
    "숫자 바로 뒤에 이 글자는 쓸 수 없습니다. 이름은 숫자로 시작할 수 없습니다",
    "después de un número no pueden ir estas letras. Un nombre no puede empezar por una cifra",
    "ces lettres ne peuvent pas suivre un nombre. Un nom ne peut pas commencer par un chiffre",
    "estas letras não podem vir depois de um número. Um nome não pode começar por um algarismo"
  ],
  long_character: [
    "'…' is for a single character. Text is written with \"…\"",
    "'…' は1文字のための書き方です。文字列は \"…\" で書いてください",
    "'…' 只能放一个字符。字符串请用 \"…\"",
    "'…'는 글자 하나를 쓰는 방법입니다. 문자열은 \"…\"로 쓰세요",
    "'…' es para un solo carácter. El texto se escribe con \"…\"",
    "'…' est pour un seul caractère. Un texte s'écrit avec \"…\"",
    "'…' é para um só caractere. O texto escreve-se com \"…\""
  ],
  else_alone: [
    "this else has no if. Is there a ; right after the if ( … ), or are \{ \} missing?",
    "この else に対応する if がありません。if ( … ) のすぐあとに「;」がありませんか。2つ以上の文は「\{ \}」で囲みます",
    "这个 else 没有对应的 if。if ( … ) 后面是不是多了分号，或者缺少 \{ \} ？",
    "이 else에 짝이 되는 if가 없습니다. if ( … ) 바로 뒤에 ;가 있거나 \{ \}가 빠지지 않았나요?",
    "este else no tiene su if. ¿Hay un ; justo después de if ( … ), o faltan \{ \}?",
    "ce else n'a pas de if. Y a-t-il un ; juste après if ( … ), ou manque-t-il \{ \} ?",
    "este else não tem o seu if. Há um ; logo depois de if ( … ), ou faltam \{ \}?"
  ],
  operands: [
    "%1 does not work with '%2' and '%3'",
    "「%2」と「%3」に「%1」は使えません",
    "'%2' 和 '%3' 之间不能使用 %1",
    "'%2'와 '%3'에는 %1를 쓸 수 없습니다",
    "%1 no funciona con '%2' y '%3'",
    "%1 ne s'applique pas à '%2' et '%3'",
    "%1 não funciona com '%2' e '%3'"
  ],
  no_member: [
    "'%1' has no member called '%2'. Look at its definition",
    "「%1」に「%2」というメンバーはありません。構造体の定義を確かめてください",
    "'%1' 没有名为 '%2' 的成员。请查看它的定义",
    "'%1'에는 '%2'라는 멤버가 없습니다. 구조체의 정의를 확인하세요",
    "'%1' no tiene ningún miembro llamado '%2'. Mira su definición",
    "'%1' n'a pas de membre '%2'. Regardez sa définition",
    "'%1' não tem um membro chamado '%2'. Veja a sua definição"
  ],
  no_member_like: [
    "'%1' has no member called '%2'. Is it '%3'?",
    "「%1」に「%2」というメンバーはありません。「%3」のことではありませんか",
    "'%1' 没有名为 '%2' 的成员。是不是想写 '%3'？",
    "'%1'에는 '%2'라는 멤버가 없습니다. '%3'을 말하는 것이 아닌가요?",
    "'%1' no tiene ningún miembro llamado '%2'. ¿Querías escribir '%3'?",
    "'%1' n'a pas de membre '%2'. Vouliez-vous écrire '%3' ?",
    "'%1' não tem um membro chamado '%2'. Queria escrever '%3'?"
  ],
  use_arrow: [
    "'%1' is a pointer to a struct: write %1->name instead of %1.name",
    "「%1」は構造体を指すポインタです。「.」ではなく「->」を使って「%1->名前」と書いてください",
    "'%1' 是指向结构体的指针：请写 %1->名字，而不是 %1.名字",
    "'%1'는 구조체를 가리키는 포인터입니다. . 대신 ->를 써서 %1->이름 으로 쓰세요",
    "'%1' es un puntero a una estructura: escribe %1->nombre en lugar de %1.nombre",
    "'%1' est un pointeur vers une structure : écrivez %1->nom au lieu de %1.nom",
    "'%1' é um ponteiro para uma estrutura: escreva %1->nome em vez de %1.nome"
  ],
  arrow_type: [
    "-> is for pointers to structs. For a struct itself write . instead",
    "「->」は構造体を指すポインタに使います。構造体そのものには「.」を使ってください",
    "-> 用于指向结构体的指针。结构体本身请用 .",
    "->는 구조체를 가리키는 포인터에 씁니다. 구조체 자체에는 .를 쓰세요",
    "-> es para punteros a estructuras. Para la estructura misma escribe .",
    "-> est pour les pointeurs vers des structures. Pour la structure elle-même, écrivez .",
    "-> é para ponteiros para estruturas. Para a própria estrutura escreva ."
  ],
  not_a_place: [
    "only something that is kept in memory, like a variable, can be here. To compare two values write ==",
    "ここに置けるのは、変数のように値を入れておける場所だけです。2つの値を比べるときは「==」と書きます",
    "这里只能是变量那样可以存放值的地方。比较两个值请写 ==",
    "여기에는 변수처럼 값을 담을 수 있는 것만 올 수 있습니다. 두 값을 비교하려면 ==를 쓰세요",
    "aquí solo puede ir algo que guarda un valor, como una variable. Para comparar dos valores escribe ==",
    "ici, il faut quelque chose qui garde une valeur, comme une variable. Pour comparer deux valeurs, écrivez ==",
    "aqui só pode estar algo que guarda um valor, como uma variável. Para comparar dois valores escreva =="
  ],
  assign_array: [
    "an array cannot get a value with =. Copy text with strcpy, and other items one by one or with memcpy",
    "配列に「=」でまとめて値を入れることはできません。文字列なら strcpy、ほかの配列なら1つずつか memcpy で写してください",
    "数组不能用 = 整体赋值。字符串请用 strcpy，其他数组请逐个复制或用 memcpy",
    "배열에는 =로 한꺼번에 값을 넣을 수 없습니다. 문자열은 strcpy로, 다른 배열은 하나씩 또는 memcpy로 복사하세요",
    "un arreglo no puede recibir un valor con =. Copia el texto con strcpy, y lo demás uno a uno o con memcpy",
    "un tableau ne peut pas recevoir de valeur avec =. Copiez un texte avec strcpy, et le reste un par un ou avec memcpy",
    "um vetor não pode receber um valor com =. Copie texto com strcpy, e o resto um a um ou com memcpy"
  ],
  read_only: [
    "'%3' is const: it cannot be changed. Leave out const if it should change",
    "「%3」は const なので、値を変えられません。変えたいときは const を外してください",
    "'%3' 是 const，不能修改。如果需要修改，请去掉 const",
    "'%3'는 const라서 값을 바꿀 수 없습니다. 바꾸려면 const를 빼세요",
    "'%3' es const: no se puede cambiar. Quita const si debe cambiar",
    "'%3' est const : on ne peut pas le modifier. Enlevez const s'il doit changer",
    "'%3' é const: não pode ser alterado. Retire const se deve mudar"
  ],
  deref_type: [
    "* before a value follows a pointer, but this is '%1'",
    "値の前の「*」はポインタの先を見る記号ですが、これはポインタではなく「%1」です",
    "值前面的 * 用于指针，但这里是 '%1'",
    "값 앞의 *는 포인터가 가리키는 곳을 봅니다. 하지만 이것은 포인터가 아니라 '%1'입니다",
    "* delante de un valor sigue un puntero, pero esto es '%1'",
    "* devant une valeur suit un pointeur, mais ceci est '%1'",
    "* antes de um valor segue um ponteiro, mas isto é '%1'"
  ],
  subscript_of: [
    "[ ] is for arrays and pointers, and this is neither",
    "「[ ]」は配列かポインタに使いますが、これはどちらでもありません",
    "[ ] 用于数组和指针，但这两者都不是",
    "[ ]는 배열이나 포인터에 씁니다. 이것은 둘 다 아닙니다",
    "[ ] es para arreglos y punteros, y esto no es ninguno de los dos",
    "[ ] est pour les tableaux et les pointeurs, et ceci n'est ni l'un ni l'autre",
    "[ ] é para vetores e ponteiros, e isto não é nenhum dos dois"
  ],
  subscript_type: [
    "the number in [ ] has to be a whole number",
    "「[ ]」の中には整数を書いてください",
    "[ ] 里面必须是整数",
    "[ ] 안에는 정수를 쓰세요",
    "el número entre [ ] tiene que ser entero",
    "le nombre entre [ ] doit être un entier",
    "o número entre [ ] tem de ser inteiro"
  ],
  args_few: [
    "'%1' needs more values between ( and )",
    "「%1」に渡す値の数が足りません。関数の宣言と数を合わせてください",
    "传给 '%1' 的参数太少，请和函数的声明保持一致",
    "'%1'에 넘기는 값의 개수가 부족합니다. 함수의 선언과 맞추세요",
    "a '%1' le faltan valores entre ( y )",
    "il manque des valeurs entre ( et ) pour '%1'",
    "faltam valores entre ( e ) para '%1'"
  ],
  args_many: [
    "'%1' takes fewer values between ( and )",
    "「%1」に渡す値の数が多すぎます。関数の宣言と数を合わせてください",
    "传给 '%1' 的参数太多，请和函数的声明保持一致",
    "'%1'에 넘기는 값의 개수가 너무 많습니다. 함수의 선언과 맞추세요",
    "'%1' recibe demasiados valores entre ( y )",
    "'%1' reçoit trop de valeurs entre ( et )",
    "'%1' recebe valores a mais entre ( e )"
  ],
  not_function: [
    "'%1' is not a function, so ( … ) cannot follow it. Another thing with the same name may hide the function",
    "「%1」は関数ではないので、「( … )」を付けて呼べません。同じ名前の変数がありませんか",
    "'%1' 不是函数，不能用 ( … ) 调用。是不是有同名的变量？",
    "'%1'는 함수가 아니므로 ( … )로 부를 수 없습니다. 이름이 같은 변수가 있지 않나요?",
    "'%1' no es una función, así que no puede ir seguido de ( … ). Quizá otra cosa tiene el mismo nombre",
    "'%1' n'est pas une fonction, donc pas de ( … ) après. Quelque chose d'autre porte peut-être le même nom",
    "'%1' não é uma função, por isso não pode ter ( … ). Talvez outra coisa tenha o mesmo nome"
  ],
  format_wrong: [
    "%1 is for '%2', but this value is '%4'. For int write %d, for long %ld, for double %f, for text %s",
    "「%1」は「%2」のための書き方ですが、渡した値は「%4」です。int は %d、long は %ld、double は %f、文字列は %s を使います",
    "%1 用于 '%2'，但这个值是 '%4'。int 用 %d，long 用 %ld，double 用 %f，字符串用 %s",
    "%1는 '%2'를 위한 것인데 넘긴 값은 '%4'입니다. int는 %d, long은 %ld, double은 %f, 문자열은 %s를 씁니다",
    "%1 es para '%2', pero este valor es '%4'. Para int escribe %d, para long %ld, para double %f, para texto %s",
    "%1 est pour '%2', mais cette valeur est '%4'. Pour int écrivez %d, pour long %ld, pour double %f, pour un texte %s",
    "%1 é para '%2', mas este valor é '%4'. Para int escreva %d, para long %ld, para double %f, para texto %s"
  ],
  format_scan: [
    "scanf needs the address of a variable of the right type: is a & missing before it, or is the type another one? (int: %d, double: %lf)",
    "scanf には変数の番地を渡します。変数の前の「&」を忘れていないか、型が合っているか確かめてください（int は %d、double は %lf）",
    "scanf 需要变量的地址：变量前面是不是缺少 & ，或者类型不对？（int 用 %d，double 用 %lf）",
    "scanf에는 변수의 주소를 넘깁니다. 변수 앞의 &를 잊지 않았는지, 자료형이 맞는지 확인하세요 (int는 %d, double은 %lf)",
    "scanf necesita la dirección de una variable del tipo correcto: ¿falta un & delante, o es otro tipo? (int: %d, double: %lf)",
    "scanf a besoin de l'adresse d'une variable du bon type : manque-t-il un & devant, ou le type est-il autre ? (int : %d, double : %lf)",
    "scanf precisa do endereço de uma variável do tipo certo: falta um & antes dela, ou o tipo é outro? (int: %d, double: %lf)"
  ],
  format_few: [
    "there is no value for %1: add one after the text",
    "「%1」に当てはめる値がありません。文字列のあとに値を足してください",
    "没有对应 %1 的值：请在字符串后面加上",
    "%1에 들어갈 값이 없습니다. 문자열 뒤에 값을 더하세요",
    "no hay ningún valor para %1: añade uno después del texto",
    "il n'y a pas de valeur pour %1 : ajoutez-en une après le texte",
    "não há nenhum valor para %1: acrescente um depois do texto"
  ],
  format_many: [
    "there are more values than % in the text",
    "文字列の中の % の数より、渡した値のほうが多くなっています",
    "传入的值比字符串里的 % 多",
    "문자열 안의 % 개수보다 넘긴 값이 더 많습니다",
    "hay más valores que % en el texto",
    "il y a plus de valeurs que de % dans le texte",
    "há mais valores do que % no texto"
  ],
  from_int: [
    "a number is given where an address (a pointer) is expected. Is a & missing before the variable?",
    "番地（ポインタ）が必要なところに数を渡しています。変数の前に「&」が必要ではありませんか",
    "这里需要地址（指针），但给的是数字。变量前面是不是缺少 & ？",
    "주소(포인터)가 필요한 곳에 수를 넘겼습니다. 변수 앞에 &가 필요하지 않나요?",
    "se da un número donde se espera una dirección (un puntero). ¿Falta un & delante de la variable?",
    "un nombre est donné là où il faut une adresse (un pointeur). Manque-t-il un & devant la variable ?",
    "é dado um número onde se espera um endereço (um ponteiro). Falta um & antes da variável?"
  ],
  to_int: [
    "an address (a pointer) is given where a number is expected. Is a * before it missing, or [ ] after it?",
    "数が必要なところに番地（ポインタ）を渡しています。前に「*」を付けるか、「[ ]」で1つを選んでください。文字列は数に入れられません",
    "这里需要数字，但给的是地址（指针）。前面是不是缺少 * ，或者后面缺少 [ ] ？",
    "수가 필요한 곳에 주소(포인터)를 넘겼습니다. 앞에 *를 붙이거나 뒤에 [ ]를 붙여 하나를 고르세요",
    "se da una dirección (un puntero) donde se espera un número. ¿Falta un * delante o [ ] detrás?",
    "une adresse (un pointeur) est donnée là où il faut un nombre. Manque-t-il un * devant, ou [ ] derrière ?",
    "é dado um endereço (um ponteiro) onde se espera um número. Falta um * antes ou [ ] depois?"
  ],
  pointers: [
    "the two pointers point to different types",
    "指している先の型がちがうポインタです。型を合わせてください",
    "两个指针指向的类型不同",
    "가리키는 자료형이 서로 다른 포인터입니다. 자료형을 맞추세요",
    "los dos punteros apuntan a tipos distintos",
    "les deux pointeurs désignent des types différents",
    "os dois ponteiros apontam para tipos diferentes"
  ],
  discards: [
    "what the pointer points to is const, and could be changed this way",
    "指している先は const（変えてはいけない値）ですが、このままでは変えられてしまいます。受け取る側にも const を付けてください",
    "指针指向的内容是 const，这样可能会被修改。请在接收方也加上 const",
    "가리키는 값은 const인데 이렇게 하면 바꿀 수 있게 됩니다. 받는 쪽에도 const를 붙이세요",
    "lo que señala el puntero es const, y así podría cambiarse",
    "ce que le pointeur désigne est const, et pourrait être modifié ainsi",
    "aquilo para que o ponteiro aponta é const, e assim poderia ser alterado"
  ],
  no_fit: [
    "the two types do not go together, and C does not turn one into the other",
    "型が合いません。Cでは、この2つの型の間で値を変換できません",
    "类型不匹配，C语言不能在这两种类型之间转换",
    "자료형이 맞지 않습니다. C에서는 이 두 자료형 사이에서 값을 바꿀 수 없습니다",
    "los dos tipos no encajan, y C no convierte uno en el otro",
    "les deux types ne vont pas ensemble, et le C ne convertit pas l'un en l'autre",
    "os dois tipos não combinam, e C não converte um no outro"
  ],
  return_nothing: [
    "this function has to return a value: write return with one",
    "この関数は値を返す約束です。return のあとに値を書いてください",
    "这个函数必须返回一个值：请在 return 后面写上",
    "이 함수는 값을 돌려주어야 합니다. return 뒤에 값을 쓰세요",
    "esta función tiene que devolver un valor: escríbelo después de return",
    "cette fonction doit renvoyer une valeur : écrivez-la après return",
    "esta função tem de devolver um valor: escreva-o depois de return"
  ],
  return_something: [
    "a void function returns nothing. Write its type instead of void if it should",
    "void の関数は値を返せません。値を返したいときは、void を int などの型に変えてください",
    "void 函数不能返回值。如果要返回值，请把 void 改成相应的类型",
    "void 함수는 값을 돌려줄 수 없습니다. 값을 돌려주려면 void를 int 같은 자료형으로 바꾸세요",
    "una función void no devuelve nada. Si debe hacerlo, escribe su tipo en lugar de void",
    "une fonction void ne renvoie rien. Si elle le doit, écrivez son type à la place de void",
    "uma função void não devolve nada. Se deve devolver, escreva o tipo em vez de void"
  ],
  void_value: [
    "this function returns nothing (void), so there is no value to use",
    "この関数は値を返さない（void）ので、結果を使うことはできません",
    "这个函数没有返回值（void），不能使用它的结果",
    "이 함수는 값을 돌려주지 않으므로(void) 결과를 쓸 수 없습니다",
    "esta función no devuelve nada (void), así que no hay ningún valor que usar",
    "cette fonction ne renvoie rien (void), il n'y a donc pas de valeur à utiliser",
    "esta função não devolve nada (void), por isso não há valor para usar"
  ],
  open_struct: [
    "the members of this struct are not known here. Its definition has to come before this line",
    "この構造体の中身が、ここではまだ分かりません。定義をこの行より前に書いてください",
    "这里还不知道这个结构体的成员。它的定义必须写在这一行之前",
    "이 구조체의 내용이 여기서는 아직 알려지지 않았습니다. 정의를 이 줄보다 앞에 쓰세요",
    "aquí no se conocen los miembros de esta estructura. Su definición tiene que ir antes de esta línea",
    "les membres de cette structure ne sont pas connus ici. Sa définition doit venir avant cette ligne",
    "aqui não se conhecem os membros desta estrutura. A sua definição tem de vir antes desta linha"
  ],
  redefinition: [
    "the name '%1' is used twice here. Choose another name, or leave out the type to give the first one a new value",
    "「%1」という名前が2回定義されています。別の名前にするか、値を変えたいだけなら型を書かずに「%1 = …」としてください",
    "名字 '%1' 在这里定义了两次。请换一个名字；如果只是想改变值，请不要写类型",
    "'%1'라는 이름이 두 번 정의되었습니다. 다른 이름을 쓰거나, 값만 바꾸려면 자료형 없이 %1 = … 로 쓰세요",
    "el nombre '%1' está definido dos veces. Elige otro nombre, o no escribas el tipo si solo quieres cambiar el valor",
    "le nom '%1' est défini deux fois. Choisissez un autre nom, ou n'écrivez pas le type pour changer seulement la valeur",
    "o nome '%1' está definido duas vezes. Escolha outro nome, ou não escreva o tipo se só quer mudar o valor"
  ],
  conflicting: [
    "'%1' was declared in another way before",
    "「%1」は、前に別の形で宣言されています。2つの宣言を同じにしてください",
    "'%1' 之前用不同的形式声明过，请让两处一致",
    "'%1'는 앞에서 다른 형태로 선언되었습니다. 두 선언을 같게 하세요",
    "'%1' se declaró antes de otra forma",
    "'%1' a été déclaré autrement avant",
    "'%1' foi declarado antes de outra forma"
  ],
  break_outside: [
    "break only works inside of a loop or a switch",
    "break は、繰り返し（for・while・do）か switch の中でだけ使えます",
    "break 只能在循环或 switch 里使用",
    "break는 반복문이나 switch 안에서만 쓸 수 있습니다",
    "break solo funciona dentro de un bucle o un switch",
    "break ne s'utilise que dans une boucle ou un switch",
    "break só funciona dentro de um ciclo ou de um switch"
  ],
  continue_outside: [
    "continue only works inside of a loop",
    "continue は、繰り返し（for・while・do）の中でだけ使えます",
    "continue 只能在循环里使用",
    "continue는 반복문 안에서만 쓸 수 있습니다",
    "continue solo funciona dentro de un bucle",
    "continue ne s'utilise que dans une boucle",
    "continue só funciona dentro de um ciclo"
  ],
  case_outside: [
    "case and default belong inside of switch ( … ) \{ … \}",
    "case と default は、switch ( … ) \{ … \} の中に書きます",
    "case 和 default 要写在 switch ( … ) \{ … \} 里面",
    "case와 default는 switch ( … ) \{ … \} 안에 씁니다",
    "case y default van dentro de switch ( … ) \{ … \}",
    "case et default vont dans switch ( … ) \{ … \}",
    "case e default ficam dentro de switch ( … ) \{ … \}"
  ],
  case_constant: [
    "after case comes a number that is known already, not a variable",
    "case のあとには、変数ではなく、決まった整数や文字を書きます",
    "case 后面要写确定的整数或字符，不能是变量",
    "case 뒤에는 변수가 아니라 정해진 정수나 글자를 씁니다",
    "después de case va un número ya conocido, no una variable",
    "après case vient un nombre déjà connu, pas une variable",
    "depois de case vem um número já conhecido, não uma variável"
  ],
  case_twice: [
    "the same value is in two cases: only one of them can run",
    "同じ値の case が2つあります。どちらか1つにしてください",
    "有两个相同值的 case，请只保留一个",
    "같은 값의 case가 두 개 있습니다. 하나만 남기세요",
    "el mismo valor está en dos case: solo puede haber uno",
    "la même valeur est dans deux case : il n'en faut qu'un",
    "o mesmo valor está em dois case: só pode haver um"
  ],
  zero_division: [
    "nothing can be divided by 0",
    "0で割ることはできません",
    "不能除以 0",
    "0으로 나눌 수 없습니다",
    "no se puede dividir entre 0",
    "on ne peut pas diviser par 0",
    "não se pode dividir por 0"
  ],
  overflow: [
    "the value %3 has no room in '%2'. Choose a larger type",
    "「%2」には %3 が入りません。もっと大きな型を使ってください",
    "'%2' 放不下 %3。请使用更大的类型",
    "'%2'에는 %3이 들어가지 않습니다. 더 큰 자료형을 쓰세요",
    "el valor %3 no cabe en '%2'. Elige un tipo más grande",
    "la valeur %3 ne tient pas dans '%2'. Choisissez un type plus grand",
    "o valor %3 não cabe em '%2'. Escolha um tipo maior"
  ],
  integer_overflow: [
    "the result is too large for '%1'. Write one of the numbers with LL at its end",
    "計算の結果が「%1」に入りきりません。数の終わりに LL を付けて、大きな型で計算してください",
    "结果超出了 '%1' 的范围。请在其中一个数后面加上 LL",
    "계산 결과가 '%1'에 들어가지 않습니다. 수의 끝에 LL을 붙여 큰 자료형으로 계산하세요",
    "el resultado es demasiado grande para '%1'. Escribe uno de los números con LL al final",
    "le résultat est trop grand pour '%1'. Écrivez l'un des nombres avec LL à la fin",
    "o resultado é grande demais para '%1'. Escreva um dos números com LL no fim"
  ],
  no_main: [
    "a C program starts in the function main. Write int main(void) \{ … \}",
    "Cのプログラムは main という関数から始まります。int main(void) \{ … \} を書いてください",
    "C程序从 main 函数开始。请写 int main(void) \{ … \}",
    "C 프로그램은 main 함수에서 시작합니다. int main(void) \{ … \}를 쓰세요",
    "un programa en C empieza en la función main. Escribe int main(void) \{ … \}",
    "un programme en C commence par la fonction main. Écrivez int main(void) \{ … \}",
    "um programa em C começa na função main. Escreva int main(void) \{ … \}"
  ],
  no_function: [
    "'%1' is called, but it is defined nowhere. Check the spelling, or write the function",
    "「%1」を呼んでいますが、その関数の中身がどこにもありません。つづりを確かめるか、関数を書いてください",
    "调用了 '%1'，但是到处都没有它的定义。请检查拼写，或者写出这个函数",
    "'%1'를 부르고 있지만 그 함수의 내용이 어디에도 없습니다. 철자를 확인하거나 함수를 쓰세요",
    "se llama a '%1', pero no está definida en ningún sitio. Revisa la ortografía o escribe la función",
    "'%1' est appelée, mais n'est définie nulle part. Vérifiez l'orthographe, ou écrivez la fonction",
    "'%1' é chamada, mas não está definida em lado nenhum. Verifique a ortografia ou escreva a função"
  ],
  array_size_missing: [
    "write how many items the array has, for example: int %1[10];",
    "配列の大きさがありません。「%1[10]」のように、いくつ入るかを書いてください",
    "请写出数组有多少个元素，例如 int %1[10];",
    "배열의 크기가 없습니다. %1[10] 처럼 몇 개가 들어가는지 쓰세요",
    "escribe cuántos elementos tiene el arreglo, por ejemplo: int %1[10];",
    "écrivez combien d'éléments a le tableau, par exemple : int %1[10];",
    "escreva quantos elementos tem o vetor, por exemplo: int %1[10];"
  ],
  size_not_constant: [
    "outside of functions the size of an array has to be a number that is known already. Use #define for it",
    "関数の外では、配列の大きさは決まった数でなければなりません。#define で名前を付けた数を使ってください",
    "在函数外面，数组的大小必须是确定的数。请用 #define 定义它",
    "함수 밖에서는 배열의 크기가 정해진 수여야 합니다. #define으로 이름을 붙인 수를 쓰세요",
    "fuera de las funciones, el tamaño de un arreglo tiene que ser un número ya conocido. Usa #define",
    "hors des fonctions, la taille d'un tableau doit être un nombre déjà connu. Utilisez #define",
    "fora das funções, o tamanho de um vetor tem de ser um número já conhecido. Use #define"
  ],
  not_constant: [
    "the first value of a global or static variable has to be known before the program starts",
    "関数の外の変数や static の変数の最初の値は、プログラムが始まる前に決まっていなければなりません。関数の中で値を入れてください",
    "全局变量或 static 变量的初始值必须在程序开始之前就能确定。请在函数里赋值",
    "전역 변수나 static 변수의 첫 값은 프로그램이 시작되기 전에 정해져 있어야 합니다. 함수 안에서 값을 넣으세요",
    "el primer valor de una variable global o static tiene que conocerse antes de que empiece el programa",
    "la première valeur d'une variable globale ou static doit être connue avant le début du programme",
    "o primeiro valor de uma variável global ou static tem de ser conhecido antes de o programa começar"
  ],
  excess: [
    "there are more values in \{ \} than there is room for",
    "「\{ \}」の中の値が、入る数より多くなっています",
    "\{ \} 里的值比能放下的多",
    "\{ \} 안의 값이 들어갈 수 있는 개수보다 많습니다",
    "hay más valores entre \{ \} de los que caben",
    "il y a plus de valeurs entre \{ \} qu'il n'y a de place",
    "há mais valores entre \{ \} do que cabem"
  ],
  label_unknown: [
    "goto jumps to '%1', but there is no line that starts with %1:",
    "goto の行き先「%1:」がこの関数の中にありません",
    "goto 的目标 '%1:' 不在这个函数里",
    "goto가 가려는 '%1:'가 이 함수 안에 없습니다",
    "goto salta a '%1', pero ninguna línea empieza con %1:",
    "goto saute à '%1', mais aucune ligne ne commence par %1:",
    "goto salta para '%1', mas nenhuma linha começa com %1:"
  ],
  return_local: [
    "the variable is gone when the function ends. Use malloc or static, or an array that the caller gives",
    "関数が終わると、この変数はなくなります。malloc や static を使うか、呼ぶ側で用意した配列を使ってください",
    "函数结束后这个变量就不存在了。请使用 malloc 或 static，或者由调用者提供数组",
    "함수가 끝나면 이 변수는 사라집니다. malloc이나 static을 쓰거나, 부르는 쪽에서 마련한 배열을 쓰세요",
    "la variable desaparece cuando termina la función. Usa malloc o static, o un arreglo de quien la llama",
    "la variable disparaît quand la fonction se termine. Utilisez malloc ou static, ou un tableau de l'appelant",
    "a variável desaparece quando a função termina. Use malloc ou static, ou um vetor de quem a chama"
  ],
  implicit_result: [
    "write the type that the function returns before its name: int, or void for none",
    "関数の名前の前に、返す値の型を書いてください。何も返さないときは void です",
    "请在函数名前面写上返回值的类型：int，或者没有返回值时写 void",
    "함수 이름 앞에 돌려줄 값의 자료형을 쓰세요. 아무것도 돌려주지 않으면 void입니다",
    "escribe antes del nombre el tipo que devuelve la función: int, o void si no devuelve nada",
    "écrivez devant le nom le type que la fonction renvoie : int, ou void si elle ne renvoie rien",
    "escreva antes do nome o tipo que a função devolve: int, ou void se não devolve nada"
  ],
  not_yet: [
    "Osumium cannot run this part of C yet. Another C compiler can",
    "Osumium は、Cのこの書き方をまだ動かせません",
    "Osumium 还不能运行C语言的这一部分",
    "Osumium은 C의 이 부분을 아직 실행할 수 없습니다",
    "Osumium todavía no puede ejecutar esta parte de C",
    "Osumium ne peut pas encore exécuter cette partie du C",
    "o Osumium ainda não consegue executar esta parte de C"
  ],
  need_scalar: [
    "a struct is neither true nor false. Compare one of its members",
    "構造体そのものは条件に使えません。中のメンバーを比べてください",
    "结构体不能作为条件。请比较它的某个成员",
    "구조체 자체는 조건으로 쓸 수 없습니다. 안의 멤버를 비교하세요",
    "una estructura no es ni verdadera ni falsa. Compara uno de sus miembros",
    "une structure n'est ni vraie ni fausse. Comparez l'un de ses membres",
    "uma estrutura não é verdadeira nem falsa. Compare um dos seus membros"
  ]
}

# These belong to the list above; they are found last, when the parts of the
# program are put together.
let AT_END = {
  no_main: [
    "every program in C starts with a function called main: int main(void) \{ … \}",
    "Cのプログラムは main という名前の関数から始まります。「int main(void) \{ … \}」を書いてください",
    "C 程序从名为 main 的函数开始。请写 int main(void) \{ … \}",
    "C 프로그램은 main이라는 함수에서 시작합니다. int main(void) \{ … \}를 쓰세요",
    "todo programa en C empieza por una función llamada main: int main(void) \{ … \}",
    "tout programme en C commence par une fonction nommée main : int main(void) \{ … \}",
    "todo programa em C começa por uma função chamada main: int main(void) \{ … \}"
  ],
  no_function: [
    "'%1' is declared, but it is not written anywhere. Check the spelling, or write the function",
    "「%1」は宣言されていますが、中身がどこにもありません。つづりを確かめるか、中身を書いてください",
    "'%1' 只有声明，没有定义。请检查拼写，或者写出它的内容",
    "'%1'는 선언만 있고 내용이 어디에도 없습니다. 철자를 확인하거나 내용을 쓰세요",
    "'%1' está declarada, pero no está escrita en ninguna parte. Revisa la ortografía o escríbela",
    "'%1' est déclarée, mais n'est écrite nulle part. Vérifiez l'orthographe, ou écrivez-la",
    "'%1' está declarada, mas não está escrita em lado nenhum. Verifique a ortografia ou escreva-a"
  ],
  not_there: [
    "this function of the standard library is still missing here. gcc or clang can run the program",
    "標準ライブラリのこの関数には、Osumiumはまだ対応していません。gcc や clang なら動かせます",
    "Osumium 还不支持标准库的这个函数。可以用 gcc 或 clang 运行这个程序",
    "Osumium은 표준 라이브러리의 이 함수를 아직 지원하지 않습니다. gcc나 clang으로는 실행할 수 있습니다",
    "Osumium todavía no tiene esta función de la biblioteca estándar. gcc o clang pueden ejecutar el programa",
    "Osumium n'a pas encore cette fonction de la bibliothèque standard. gcc ou clang peuvent exécuter le programme",
    "o Osumium ainda não tem esta função da biblioteca padrão. O gcc ou o clang podem executar o programa"
  ],
  no_header: [
    "this header of C is still missing here. gcc or clang can run the program",
    "Cのこのヘッダーには、Osumiumはまだ対応していません。gcc や clang なら動かせます",
    "Osumium 还不支持 C 语言的这个头文件。可以用 gcc 或 clang 运行这个程序",
    "Osumium은 C의 이 헤더를 아직 지원하지 않습니다. gcc나 clang으로는 실행할 수 있습니다",
    "Osumium todavía no tiene este archivo de cabecera de C. gcc o clang pueden ejecutar el programa",
    "Osumium n'a pas encore ce fichier d'en-tête de C. gcc ou clang peuvent exécuter le programme",
    "o Osumium ainda não tem este arquivo de cabeçalho de C. O gcc ou o clang podem executar o programa"
  ]
}

# What a program can do wrong when it runs. The first ones can happen
# anywhere: runtime/c/start.os knows them by their place in this list.
let AT_RUN = [
  "deep", "crash", "arithmetic", "abort", "null", "free_twice", "free_wrong",
  "assert"
]
let RUN_HINTS = {
  deep: [
    "too many function calls are inside each other, or the local variables need more memory than there is. Does the recursion have an end?",
    "関数の呼び出しが深くなりすぎたか、ローカル変数が大きすぎます。自分自身を呼ぶ関数（再帰）に、終わる条件があるか確かめてください",
    "函数调用嵌套得太深，或者局部变量占用的内存太多。请检查递归是否有结束条件",
    "함수 호출이 너무 깊어졌거나 지역 변수가 너무 큽니다. 재귀에 끝나는 조건이 있는지 확인하세요",
    "hay demasiadas llamadas a funciones una dentro de otra, o las variables locales ocupan demasiada memoria. ¿Tiene fin la recursión?",
    "trop d'appels de fonctions sont imbriqués, ou les variables locales prennent trop de mémoire. La récursion a-t-elle une fin ?",
    "há demasiadas chamadas de funções umas dentro das outras, ou as variáveis locais ocupam memória demais. A recursão tem fim?"
  ],
  crash: [
    "the program used memory that is not its own: a pointer without a valid address, memory after free(), a place outside of an array, or a text of the program that was changed",
    "使ってはいけないメモリーに触れました。値を入れていないポインター、free() したあとのメモリー、配列の外、書き換えられない文字列（\"…\"）などが原因です",
    "程序访问了不属于它的内存：没有有效地址的指针、free() 之后的内存、数组以外的位置，或者修改了不能修改的字符串",
    "프로그램이 쓰면 안 되는 메모리를 건드렸습니다. 올바른 주소가 없는 포인터, free() 한 뒤의 메모리, 배열 바깥, 바꿀 수 없는 문자열(\"…\") 등이 원인입니다",
    "el programa usó memoria que no es suya: un puntero sin dirección válida, memoria después de free(), un lugar fuera de un array o un texto del programa que no se puede cambiar",
    "le programme a utilisé de la mémoire qui n'est pas à lui : un pointeur sans adresse valide, de la mémoire après free(), une place hors d'un tableau, ou un texte du programme qu'on ne peut pas modifier",
    "o programa usou memória que não é sua: um ponteiro sem endereço válido, memória depois de free(), um lugar fora de um vetor ou um texto do programa que não se pode alterar"
  ],
  arithmetic: [
    "a whole number was divided by 0, or the result does not fit",
    "整数を 0 で割ったか、答えが型の範囲に入りません",
    "整数除以了 0，或者结果超出了范围",
    "정수를 0으로 나누었거나 결과가 범위를 넘었습니다",
    "se dividió un entero entre 0, o el resultado no cabe",
    "un entier a été divisé par 0, ou le résultat ne tient pas",
    "um inteiro foi dividido por 0, ou o resultado não cabe"
  ],
  abort: [
    "the program ended itself with abort()",
    "プログラムが abort() で自分から止まりました",
    "程序用 abort() 自己结束了",
    "프로그램이 abort()로 스스로 멈췄습니다",
    "el programa terminó por sí mismo con abort()",
    "le programme s'est arrêté lui-même avec abort()",
    "o programa terminou-se a si mesmo com abort()"
  ],
  null: [
    "the pointer is NULL: it points to nothing. Check it before you use it, for example: if (p != NULL)",
    "ポインターが NULL で、どこも指していません。使う前に「if (p != NULL)」のように確かめるか、正しい場所を指すようにしてください",
    "指针是 NULL，没有指向任何东西。使用之前请先检查，例如 if (p != NULL)",
    "포인터가 NULL이라서 아무것도 가리키지 않습니다. 쓰기 전에 if (p != NULL) 처럼 확인하세요",
    "el puntero es NULL: no apunta a nada. Compruébalo antes de usarlo, por ejemplo: if (p != NULL)",
    "le pointeur est NULL : il ne pointe sur rien. Vérifiez-le avant de l'utiliser, par exemple : if (p != NULL)",
    "o ponteiro é NULL: não aponta para nada. Verifique-o antes de o usar, por exemplo: if (p != NULL)"
  ],
  free_twice: [
    "this memory was given back with free() already. After free(p), write p = NULL;",
    "このメモリーは、すでに free() で返しています。free(p) のあとに「p = NULL;」と書いておくと防げます",
    "这块内存已经用 free() 释放过了。在 free(p) 之后写上 p = NULL;",
    "이 메모리는 이미 free()로 돌려주었습니다. free(p) 다음에 p = NULL; 이라고 쓰면 막을 수 있습니다",
    "esta memoria ya se devolvió con free(). Después de free(p), escribe p = NULL;",
    "cette mémoire a déjà été rendue avec free(). Après free(p), écrivez p = NULL;",
    "esta memória já foi devolvida com free(). Depois de free(p), escreva p = NULL;"
  ],
  free_wrong: [
    "only an address that malloc(), calloc() or realloc() returned can be given back, or something was written outside of its memory",
    "free() に渡せるのは malloc()・calloc()・realloc() が返したアドレスだけです。確保した範囲の外に書きこんだときも、こうなります",
    "只有 malloc()、calloc()、realloc() 返回的地址才能释放；在分配的范围以外写入时也会这样",
    "malloc(), calloc(), realloc()가 돌려준 주소만 free()에 넘길 수 있습니다. 확보한 범위 밖에 썼을 때도 이렇게 됩니다",
    "solo se puede devolver una dirección que dieron malloc(), calloc() o realloc(); también pasa si se escribió fuera de esa memoria",
    "on ne peut rendre qu'une adresse donnée par malloc(), calloc() ou realloc() ; cela arrive aussi quand on a écrit hors de cette mémoire",
    "só se pode devolver um endereço dado por malloc(), calloc() ou realloc(); também acontece se algo foi escrito fora dessa memória"
  ],
  assert: [
    "the condition in assert( … ) is not true",
    "assert( … ) に書いた条件が成り立っていません",
    "assert( … ) 里的条件不成立",
    "assert( … )에 쓴 조건이 성립하지 않습니다",
    "la condición de assert( … ) no se cumple",
    "la condition de assert( … ) n'est pas vraie",
    "a condição de assert( … ) não é verdadeira"
  ],
  zero: [
    "a whole number cannot be divided by 0. Check the number first, for example: if (b != 0)",
    "整数を 0 で割ることはできません。割る前に「if (b != 0)」のように確かめてください",
    "整数不能除以 0。请先检查除数，例如 if (b != 0)",
    "정수를 0으로 나눌 수 없습니다. 나누기 전에 if (b != 0) 처럼 확인하세요",
    "un entero no se puede dividir entre 0. Compruébalo antes, por ejemplo: if (b != 0)",
    "on ne peut pas diviser un entier par 0. Vérifiez d'abord, par exemple : if (b != 0)",
    "um inteiro não pode ser dividido por 0. Verifique antes, por exemplo: if (b != 0)"
  ],
  index: [
    "the array does not have this place. The first one is 0, and the last one is the size - 1",
    "配列のその番号の場所はありません。番号は 0 から始まり、最後は「大きさ − 1」です",
    "数组没有这个位置。下标从 0 开始，最后一个是大小 - 1",
    "배열에 그 번호의 자리가 없습니다. 번호는 0부터 시작하고, 마지막은 크기 - 1입니다",
    "el array no tiene ese lugar. El primero es 0 y el último es el tamaño - 1",
    "le tableau n'a pas cette place. La première est 0, et la dernière la taille - 1",
    "o vetor não tem esse lugar. O primeiro é 0 e o último é o tamanho - 1"
  ],
  never: [
    "the program came to a place that it said it would never reach",
    "決して来ないはずだと書かれている場所に来ました",
    "程序到达了声明为不可能到达的地方",
    "절대 오지 않는다고 적힌 곳에 왔습니다",
    "el programa llegó a un lugar al que dijo que nunca llegaría",
    "le programme est arrivé à un endroit qu'il disait ne jamais atteindre",
    "o programa chegou a um lugar a que disse que nunca chegaria"
  ]
}

fn at_run(language, id) {
  if language == speak.NONE {
    return ""
  }
  return WORD[language] + RUN_HINTS[id][index_of(ORDER, language)]
}

# Problems that share a text.
let SAME = {
  implicit_like: "undeclared_like", undeclared_here: "undeclared",
  expected_end: "close_brace", suffix_point: "suffix",
  read_only_object: "read_only", other_kind: "redefinition",
  struct_again: "redefinition", member_twice: "redefinition",
  parameter_twice: "redefinition", default_outside: "case_outside",
  storage_unknown: "open_struct", sizeof_open: "open_struct",
  pointer_open: "open_struct", member_open: "open_struct",
  parameter_open: "open_struct", excess_array: "excess",
  excess_struct: "excess", excess_scalar: "excess", excess_union: "excess",
  text_long: "excess", implicit_int: "implicit_result",
  invalid_initializer: "no_fit", initializer_array: "no_fit",
  no_object: "no_function",
  cast_struct: "no_fit", cast_pointer: "no_fit",
  cast_from_pointer: "no_fit", choice_types: "no_fit",
  not_function_value: "not_function", deref_void: "void_value",
  size_not_int: "subscript_type", switch_type: "case_constant",
  overflow_unsigned: "overflow", overflow_plain: "overflow"
}

# The text for a problem in this language, or nil.
fn of(language, x) {
  if language == speak.NONE {
    return nil
  }
  id = x.id
  if id == "expected" {
    what = x.items[1]
    if what == "';'" or contains(what, "';'") and x.kind == "error" {
      id = "semicolon"
    } else if what == "')'" {
      id = "close_paren"
    } else if what == "']'" {
      id = "close_bracket"
    } else if what == "'('" {
      id = "open_paren"
    } else if what == "'\}'" {
      id = "close_brace"
    } else if what == "expression" {
      id = "expression"
    } else if starts_with(what, "identifier") {
      id = "identifier"
    } else {
      return nil
    }
  } else if id == "format_wrong" and get(x, "scan", false) {
    id = "format_scan"
  }
  for start in ["discards", "pointers", "from_int", "to_int", "no_fit"] {
    if starts_with(id, start + "_") {
      id = start
    }
  }
  id = get(SAME, id, id)
  texts = get(HINTS, id, get(AT_END, id))
  if texts == nil {
    return nil
  }
  return texts[index_of(ORDER, language)]
}
