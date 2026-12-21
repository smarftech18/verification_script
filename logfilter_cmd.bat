@echo off
rem ============================================================
rem  logfilter_cmd.bat  ログ抽出バッチ
rem
rem  ■何をするバッチか
rem    ログファイルを1行ずつ読み、指定した条件に合う行だけを別ファイルに書き出す。
rem
rem  ■ログ形式（1行 = 1件、項目はスペース区切り）
rem    日付 時刻 端末番号 IPアドレス 店舗コード 画面ID 動作内容
rem    例: 2026/12/21 10:15:30.123 T001 192.168.1.10 S0123 SCR001 精算ボタン押下
rem
rem  ■ファイルの構成
rem    上の「メイン処理」が目次になっていて、実際の処理は下のサブルーチン
rem    （:ラベル名 から exit /b まで）に分けて書いている。
rem    まずメイン処理を読み、詳しく知りたいところだけサブルーチンを読めばよい。
rem
rem  ■保存形式
rem    Shift_JIS（メモ帳では ANSI）・改行 CRLF・BOM なしで保存する。
rem
rem  ■仕様変更するときに見る場所（メモ帳の Ctrl+F で CHG-1 などを検索）
rem    CHG-1 オプションを追加・名前変更する
rem          → :init_options、メイン処理の引数解析、:usage
rem    CHG-2 ログの項目の並び順・項目数が変わる
rem          → 冒頭の「ログの列の設定」だけ（処理の中身は直さなくてよい）
rem    CHG-3 項目で絞り込む条件を増やす
rem          → CHG-1 ＋ 列の設定 ＋ :prepare_columns ＋ :scan_file
rem    CHG-4 ログの日時の形式が変わる → :prepare_datetime
rem    CHG-5 読み込むファイルの拡張子を変える → :run_extract
rem    CHG-6 扱える文字コードを増やす → :check_options
rem    CHG-7 出力ファイル名の既定値を変える → :default_output_name
rem ============================================================

rem  変数をこのバッチの中だけで使う。遅延環境変数は無効（ログ中の ! を守るため）
setlocal DisableDelayedExpansion


rem ############################################################
rem  ログの列の設定        【ログの形式が変わったら、ここだけ直す】
rem  [CHG-2]
rem ############################################################
rem  ログの1行をスペースで区切ったとき、各項目が「左から何番目」にあるかを
rem  数字で書く。
rem
rem    ・ログにない項目は 0 にする。0 にした項目のオプションは使えなくなる
rem      （指定するとエラーになる）。
rem    ・日付と時刻は 0 にできない。
rem    ・COL_FIXED は「動作内容より前にある項目の数」。
rem      検索に使わない項目（ユーザーIDなど）があれば、それも数に含める。
rem      COL_FIXED より後ろは、すべて動作内容として扱う（スペースを含んでよい）。
rem    ・設定できる番号は 1～25。
rem
rem  ■設定例
rem    ログが「日付 時刻 IPアドレス 端末番号 ユーザーID 動作内容」の場合
rem      COL_DATE=1  COL_TIME=2  COL_IP=3  COL_TABLET_NO=4
rem      COL_STORE_CD=0  COL_SCREEN_ID=0  COL_FIXED=5
rem    （ユーザーIDは検索に使わないので設定はないが、COL_FIXED の数には含める）
rem ------------------------------------------------------------
rem 日付
set "COL_DATE=1"
rem 時刻
set "COL_TIME=2"
rem 端末番号
set "COL_TABLET_NO=3"
rem IPアドレス
set "COL_IP=4"
rem 店舗コード
set "COL_STORE_CD=5"
rem 画面ID（下の「画面IDが動作内容の先頭にある場合」も参照）
set "COL_SCREEN_ID=6"
rem 動作内容より前にある項目の数
set "COL_FIXED=6"

rem ------------------------------------------------------------
rem  ■画面IDが動作内容の先頭にある場合
rem    例: 2026/12/21 10:15:30.123 T001 192.168.1.10 S0101 【SCR004】精算ボタン押下
rem    のように、画面IDが括弧で囲まれて動作内容の先頭にある場合は、
rem      COL_SCREEN_ID=act にする（act = 動作内容の中にある、という意味）
rem      SCREEN_ID_BRACKETS に、画面IDを囲む括弧の文字を2つ続けて書く
rem      COL_FIXED は、画面IDより前の項目の数にする（上の例なら 5）
rem    括弧と動作内容の間にスペースがあってもなくても、どちらでも動く。
rem    COL_SCREEN_ID が番号のときは、SCREEN_ID_BRACKETS は使われない。
rem ------------------------------------------------------------
rem 画面IDを囲む括弧（全角なら【】、半角なら []）
set "SCREEN_ID_BRACKETS=【】"


rem ############################################################
rem  メイン処理
rem ############################################################

rem  オプションの変数を初期化する
call :init_options

rem ------------------------------------------------------------
rem  引数の解析
rem    「オプション名 値」の2つずつ読み、shift で2つずらして繰り返す。
rem    パーセント・チルダ・数字の形で、何番目かの引数を " を外して取り出せる。
rem  [CHG-1] オプションを追加・名前変更するときは、下の対応表を直す
rem ------------------------------------------------------------
:parse_args
if "%~1"=="" goto parse_done

set "OPT=%~1"
if /i "%OPT%"=="-h" goto show_help
if /i "%OPT%"=="/?" goto show_help

rem  オプション名 → 値を入れる変数名
set "KEY="
if /i "%OPT%"=="-i"              set "KEY=F_IN"
if /i "%OPT%"=="-o"              set "KEY=F_OUT"
if /i "%OPT%"=="-startDateTime"  set "KEY=F_START"
if /i "%OPT%"=="-endDateTime"    set "KEY=F_END"
if /i "%OPT%"=="-tabletNo"       set "KEY=F_TABLET_NO"
if /i "%OPT%"=="-ip"             set "KEY=F_IP"
if /i "%OPT%"=="-storeCd"        set "KEY=F_STORE_CD"
if /i "%OPT%"=="-screenId"       set "KEY=F_SCREEN_ID"
if /i "%OPT%"=="-act"            set "KEY=F_ACT"
if /i "%OPT%"=="-encoding"       set "KEY=F_ENCODING"

if not defined KEY (
  echo [ERROR] 未定義のオプションです: %OPT%
  goto fail
)
if "%~2"=="" (
  echo [ERROR] %OPT% の値がありません。
  goto fail
)

rem  KEY に入っている名前の変数に値を入れる（例: set "F_IP=192.168.1.10"）
set "%KEY%=%~2"
shift
shift
goto parse_args
:parse_done

rem ------------------------------------------------------------
rem  準備 → 抽出 → 結果表示
rem    各サブルーチンはエラーのとき終了コード 1 を返す。
rem    if errorlevel 1 は「直前の終了コードが 1 以上なら」の意味。
rem ------------------------------------------------------------
call :check_options
if errorlevel 1 goto fail

call :prepare_columns
if errorlevel 1 goto fail

call :prepare_output

call :prepare_datetime
if errorlevel 1 goto fail

call :prepare_act_pattern

call :run_extract
if errorlevel 1 goto fail

call :show_result
call :cleanup

rem  終了コード: 0 = 抽出あり / 1 = 該当なし
if %HIT%==0 (endlocal & exit /b 1)
endlocal & exit /b 0

rem  エラー終了（終了コード 2）
:fail
call :cleanup
endlocal
exit /b 2

rem  ヘルプ表示して終了（終了コード 0）
:show_help
call :usage
endlocal
exit /b 0


rem ############################################################
rem  ここから下はサブルーチン（call で呼ばれたときだけ実行される）
rem ############################################################

rem ============================================================
rem  :init_options  オプションの変数を初期化する
rem  [CHG-1] オプションを追加したら、ここにも1行追加する
rem ============================================================
:init_options
rem インプットファイル（-i）
set "F_IN="
rem アウトプットファイル（-o）
set "F_OUT="
rem 開始日時（-startDateTime）
set "F_START="
rem 終了日時（-endDateTime）
set "F_END="
rem 端末番号（-tabletNo）
set "F_TABLET_NO="
rem IPアドレス（-ip）
set "F_IP="
rem 店舗コード（-storeCd）
set "F_STORE_CD="
rem 画面ID（-screenId）
set "F_SCREEN_ID="
rem 動作内容（-act）
set "F_ACT="
rem 入力ファイルの文字コード（-encoding）。既定は sjis
set "F_ENCODING=sjis"
rem 一時ファイル（-act のときだけ使う）
set "PAT="
exit /b 0


rem ============================================================
rem  :check_options  必須チェックと文字コードの決定
rem    CP    … 入力ログを読むときのコードページ（932 = Shift_JIS、65001 = UTF-8）
rem    OLDCP … 今のコードページ。読み終わったら元に戻すために覚えておく
rem  [CHG-6] 文字コードを増やすときは、if の行とエラーメッセージを直す
rem ============================================================
:check_options
if not defined F_IN (
  echo [ERROR] -i でインプットファイルを指定してください。
  echo.
  call :usage
  exit /b 1
)

set "CP="
if /i "%F_ENCODING%"=="sjis" set "CP=932"
if /i "%F_ENCODING%"=="utf8" set "CP=65001"
if not defined CP (
  echo [ERROR] -encoding は sjis か utf8 を指定してください。
  exit /b 1
)

rem  chcp の表示「現在のコード ページ: 932」から番号だけを取り出す
for /f "tokens=2 delims=:" %%c in ('chcp') do set /a OLDCP=%%c
exit /b 0


rem ============================================================
rem  :prepare_columns  列の設定を、for /f で使う変数の文字に変換する
rem
rem    for /f で1行を区切ると、1番目は a、2番目は b…という変数に入る。
rem    列の設定の番号（3 など）を、この文字（c など）に変換して V_xxx に入れる。
rem      例: COL_TABLET_NO=3 → V_TAB=c
rem    :scan_file では V_xxx を使って「何番目の項目と比べるか」を決めている。
rem
rem    あわせて、次の設定ミスをチェックする。
rem      ・番号が数字でない、COL_FIXED より大きい
rem      ・日付・時刻が 0
rem      ・ログにない項目（0）のオプションが指定された
rem      ・COL_SCREEN_ID=act なのに、括弧の設定がない
rem
rem    V_REST … 動作内容（COL_FIXED より後ろの残り全部）が入る変数の文字。
rem              画面IDが動作内容の先頭にある場合に使う。
rem  [CHG-3] 条件を増やすときは、call :col_letter の行と、
rem          オプションのチェックを1組追加する
rem ============================================================
:prepare_columns
rem  COL_FIXED が 1～25 の数字かチェック
if not defined COL_FIXED goto prepare_columns_error
set "N="
set /a N=COL_FIXED 2>nul
if not "%N%"=="%COL_FIXED%" goto prepare_columns_error
if %N% lss 1 goto prepare_columns_error
if %N% gtr 25 goto prepare_columns_error

rem  番号 → 文字に変換（required は 0 を許さない）
call :col_letter COL_DATE V_DATE required
if errorlevel 1 exit /b 1
call :col_letter COL_TIME V_TIME required
if errorlevel 1 exit /b 1
call :col_letter COL_TABLET_NO V_TAB
if errorlevel 1 exit /b 1
call :col_letter COL_IP V_IP
if errorlevel 1 exit /b 1
call :col_letter COL_STORE_CD V_STORE
if errorlevel 1 exit /b 1
rem  画面ID：番号なら変換、act なら動作内容の先頭から取り出す方式にする
set "V_SCR="
set "SCR_IN_ACT="
if /i "%COL_SCREEN_ID%"=="act" (
  set "SCR_IN_ACT=1"
  if not defined SCREEN_ID_BRACKETS (
    echo [設定エラー] COL_SCREEN_ID=act のときは SCREEN_ID_BRACKETS を設定してください。
    exit /b 1
  )
) else (
  call :col_letter COL_SCREEN_ID V_SCR
  if errorlevel 1 exit /b 1
)

rem  動作内容（残り全部）が入る変数の文字。COL_FIXED=6 なら7番目の g
set "ALPHA=abcdefghijklmnopqrstuvwxyz"
call set "V_REST=%%ALPHA:~%COL_FIXED%,1%%"

rem  形式チェック用：動作内容の手前の、最後の項目の文字
call :col_letter COL_FIXED V_LAST required
if errorlevel 1 exit /b 1

rem  ログにない項目のオプションが指定されていないかチェック
if defined F_TABLET_NO if not defined V_TAB (
  echo [ERROR] このログには端末番号の項目がないため、-tabletNo は使えません。
  exit /b 1
)
if defined F_IP if not defined V_IP (
  echo [ERROR] このログには IP アドレスの項目がないため、-ip は使えません。
  exit /b 1
)
if defined F_STORE_CD if not defined V_STORE (
  echo [ERROR] このログには店舗コードの項目がないため、-storeCd は使えません。
  exit /b 1
)
if defined F_SCREEN_ID if not defined V_SCR if not defined SCR_IN_ACT (
  echo [ERROR] このログには画面IDの項目がないため、-screenId は使えません。
  exit /b 1
)
exit /b 0

:prepare_columns_error
echo [設定エラー] COL_FIXED は 1～25 の数字にしてください: %COL_FIXED%
exit /b 1


rem ============================================================
rem  :col_letter  列の番号を、for /f の変数の文字に変換する
rem    使い方: call :col_letter 設定の変数名 結果の変数名 [required]
rem      例: call :col_letter COL_IP V_IP → COL_IP=4 なら V_IP=d
rem    番号が 0 のときは結果を空にする（required を付けたときはエラー）。
rem    番号が数字でない、または COL_FIXED より大きいときはエラー。
rem ============================================================
:col_letter
setlocal EnableDelayedExpansion
set "n=!%~1!"
if "!n!"=="" goto col_letter_error

rem  set /a で数値にしたものと元の値が同じなら、数字だけでできている
set "x="
set /a x=n 2>nul
if not "!x!"=="!n!" goto col_letter_error
if !n! gtr %COL_FIXED% goto col_letter_error

if !n!==0 (
  if /i "%~3"=="required" goto col_letter_error
  endlocal & set "%~2=" & exit /b 0
)

rem  1 → a、2 → b … のように、アルファベットの n 番目の文字を取り出す
set "LETTERS=abcdefghijklmnopqrstuvwxy"
set /a i=n-1
for %%i in (!i!) do set "r=!LETTERS:~%%i,1!"
endlocal & set "%~2=%r%" & exit /b 0

:col_letter_error
echo [設定エラー] %~1 の値が不正です: !n!
echo              1～COL_FIXED の数字（日付・時刻以外は 0 も可）にしてください。
endlocal
exit /b 1


rem ============================================================
rem  :prepare_output  出力ファイルのフルパスを OUT に入れる
rem ============================================================
:prepare_output
if not defined F_OUT call :default_output_name

rem  ~f でフルパスに変換、~dp でフォルダ部分を取り出す
for %%o in ("%F_OUT%") do set "OUT=%%~fo"
for %%o in ("%OUT%") do if not exist "%%~dpo" mkdir "%%~dpo"
exit /b 0


rem ============================================================
rem  :default_output_name  -o がないときの出力ファイル名を作る
rem    例: result_20261221_090503.log
rem    date の例 2026/12/21、time の例  9:05:03.12（10時前は先頭がスペース）
rem  [CHG-7] 既定のファイル名を変えるときは、最後の set の行を直す
rem ============================================================
:default_output_name
for /f "tokens=1-3 delims=/- " %%x in ("%date%") do set "YMD=%%x%%y%%z"
set "HMS=%time: =0%"
set "F_OUT=result_%YMD%_%HMS:~0,2%%HMS:~3,2%%HMS:~6,2%.log"
exit /b 0


rem ============================================================
rem  :prepare_datetime  日時条件の下限 DT_LO と上限 DT_HI を決める
rem    -startDateTime … この日時以降（指定した日時を含む）
rem    -endDateTime   … この日時まで（指定した日時を含む）
rem    指定がない側は「制限なし」を表す一番小さい値・一番大きい値のまま。
rem  [CHG-4] ログの日時の形式が変わったら、TS と DT_LO・DT_HI の初期値を直す
rem ============================================================
:prepare_datetime
set "USE_DT="
set "DT_LO=0000/00/00 00:00:00.000"
set "DT_HI=9999/99/99 99:99:99.999"
rem  正しい日時の形（正規表現）。[0-9] は数字1文字、\. はピリオドそのもの
set "TS=[0-9][0-9][0-9][0-9]/[0-9][0-9]/[0-9][0-9] [0-9][0-9]:[0-9][0-9]:[0-9][0-9]\.[0-9][0-9][0-9]"

if defined F_START (
  call :check_datetime "-startDateTime" "%F_START%"
  if errorlevel 1 exit /b 1
  set "DT_LO=%F_START%"
  set "USE_DT=1"
)

if defined F_END (
  call :check_datetime "-endDateTime" "%F_END%"
  if errorlevel 1 exit /b 1
  set "DT_HI=%F_END%"
  set "USE_DT=1"
)

if "%DT_LO%" GTR "%DT_HI%" (
  echo [ERROR] -startDateTime が -endDateTime より後になっています。
  exit /b 1
)
exit /b 0


rem ============================================================
rem  :check_datetime  日時の形式をチェックする
rem    使い方: call :check_datetime "オプション名" "日時"
rem    形式が正しければ 0、違えばエラーを表示して 1 を返す。
rem    findstr の /x は「行全体が一致」の意味。
rem ============================================================
:check_datetime
echo(%~2| findstr /r /x /c:"%TS%" >nul
if not errorlevel 1 exit /b 0
echo [ERROR] %~1 の形式が不正です: %~2
echo         yyyy/MM/dd HH:mm:ss.fff の形で指定してください。
exit /b 1


rem ============================================================
rem  :prepare_act_pattern  ログを読むコマンド SRC を決める
rem    -act なし: type で全行を読む
rem    -act あり: 検索語を一時ファイル PAT に書き、findstr で含む行だけ読む
rem
rem    検索語は、ログと同じ文字コードで書く必要がある。
rem    そのため chcp で切り替えてから書き、すぐ元に戻す。
rem    検索語に記号があっても安全に書けるよう、書くときだけ遅延環境変数を使い、
rem    びっくりマークで変数を囲んで値を出している。
rem    ※ ( ) の中を英数字だけにしている理由は :scan_file を参照。
rem ============================================================
:prepare_act_pattern
set "SRC=type"
if not defined F_ACT exit /b 0

set "PAT=%TEMP%\lf_pat_%RANDOM%%RANDOM%.txt"
set SRC=findstr /l /g:"%PAT%"
(
  chcp %CP% >nul
  setlocal EnableDelayedExpansion
  (echo(!F_ACT!)>"%PAT%"
  endlocal
  chcp %OLDCP% >nul
)
exit /b 0


rem ============================================================
rem  :run_extract  入力ファイルを1つずつ :scan_file に渡す
rem    -i の値をカンマで分け、フォルダなら中の *.log と *.txt を、
rem    ファイル・ワイルドカードなら存在するファイルを対象にする。
rem    ブロック全体を出力ファイルにリダイレクトしているので、
rem    :scan_file の中の echo はすべて出力ファイルに書き込まれる。
rem  [CHG-5] 拡張子を増やすときは、*.log と *.txt の並びに追加する
rem ============================================================
:run_extract
set /a NFILE=0, TOTAL=0, HIT=0, BAD=0

> "%OUT%" (
  for %%P in ("%F_IN:,=","%") do (
    if exist "%%~P\*" (
      for %%F in ("%%~P\*.log" "%%~P\*.txt") do call :scan_file "%%~fF"
    ) else (
      for %%F in ("%%~P") do if exist "%%~fF" call :scan_file "%%~fF"
    )
  )
)

if %NFILE%==0 (
  echo [ERROR] 対象の入力ファイルが見つかりません: %F_IN%
  del "%OUT%" >nul 2>&1
  exit /b 1
)
exit /b 0


rem ============================================================
rem  :scan_file  1ファイルを1行ずつ読み、条件に合う行を出力する
rem    使い方: call :scan_file "ファイルのフルパス"
rem
rem  ■chcp の切り替えから戻すまでを ( ) で囲み、中を英数字だけにしている理由
rem    cmd はバッチファイルを1行ずつ読みながら実行する。UTF-8 に切り替えている間に
rem    日本語の行を読むと、Shift_JIS の文字が UTF-8 として読まれて壊れる。
rem    ( ) で囲んだ部分は実行前にまとめて読み込まれるので、切り替え中に新しい行を
rem    読まずに済む。念のため ( ) の中には日本語を書かず、説明はここにまとめている。
rem    → ( ) の中に日本語を書かないこと。chcp を戻す前に ( ) の外へ出ないこと。
rem
rem  ■( ) の中の英語コメントとの対応
rem    format   … COL_FIXED 個の項目がそろっているか（足りなければ形式不一致）
rem    tabletNo … 端末番号の項目と比べる
rem    ip       … IPアドレスの項目と比べる
rem    storeCd  … 店舗コードの項目と比べる
rem    screenId … 画面IDの項目と比べる。
rem               COL_SCREEN_ID=act のときは、動作内容を SCREEN_ID_BRACKETS の
rem               括弧で区切り、最初の部分（括弧の中の画面ID）と比べる。
rem               例: 【SCR004】精算ボタン押下 → SCR004 と比べる
rem    datetime … 日付と時刻をつなげて、下限より前・上限より後なら外す
rem    output   … 目印がすべて残っている行だけ、元の行をそのまま出力する
rem
rem  ■1行の判定方法
rem    1行をスペースで区切り、1番目から順に a、b、c… の変数に入れる。
rem    tokens=1-6* なら 1～6番目を a～f に、残り全部を g に入れる。
rem    6 の部分は列の設定の COL_FIXED が入る。
rem
rem    どの変数と比べるかは、列の設定から作った V_xxx（:prepare_columns 参照）で決まる。
rem    コードの中の「パーセント3つ＋V_TAB＋パーセント」という書き方は、
rem    V_TAB が c なら、バッチ実行時に for の変数 c に置き換わる。
rem    そのため、列の位置が変わってもこの中は直さなくてよい。
rem
rem    条件ごとに「一致したか」の目印 M_xxx を作る。
rem      条件が未指定なら最初から一致扱い（1）にしておく。
rem      指定値はカンマ区切りで複数書けるので、for で1つずつ比べる。
rem      このときの for の変数は大文字の V にしている。
rem      a～z の小文字は項目用に使うため、重ならないようにしている。
rem    最後に、目印がすべて残っている行だけを出力する。
rem
rem  [CHG-3] 条件を増やすときは、判定の3行を1組コピーして書き換え、
rem          最後の if defined の並びにも目印を追加する
rem ============================================================
:scan_file
rem  出力ファイル自身は読まない
if /i "%~1"=="%OUT%" exit /b 0
set /a NFILE+=1

(
  chcp %CP% >nul

  for /f "delims=" %%L in ('%SRC% "%~1"') do (
    set /a TOTAL+=1

    for /f "tokens=1-%COL_FIXED%*" %%a in ("%%L") do (
      rem format
      set "M_FMT=1"
      if "%%%V_LAST%"=="" (
        set "M_FMT="
        set /a BAD+=1
      )

      rem tabletNo : F_TABLET_NO vs V_TAB
      set "M_TAB="
      if not defined F_TABLET_NO set "M_TAB=1"
      for %%V in (%F_TABLET_NO%) do if /i "%%%V_TAB%"=="%%~V" set "M_TAB=1"

      rem ip : F_IP vs V_IP
      set "M_IP="
      if not defined F_IP set "M_IP=1"
      for %%V in (%F_IP%) do if /i "%%%V_IP%"=="%%~V" set "M_IP=1"

      rem storeCd : F_STORE_CD vs V_STORE
      set "M_STORE="
      if not defined F_STORE_CD set "M_STORE=1"
      for %%V in (%F_STORE_CD%) do if /i "%%%V_STORE%"=="%%~V" set "M_STORE=1"

      rem screenId : F_SCREEN_ID vs V_SCR, or head of V_REST in brackets
      set "M_SCR="
      if not defined F_SCREEN_ID set "M_SCR=1"
      if defined V_SCR for %%V in (%F_SCREEN_ID%) do if /i "%%%V_SCR%"=="%%~V" set "M_SCR=1"
      if defined SCR_IN_ACT for /f "delims=%SCREEN_ID_BRACKETS%" %%S in ("%%%V_REST%") do for %%V in (%F_SCREEN_ID%) do if /i "%%S"=="%%~V" set "M_SCR=1"

      rem datetime : V_DATE V_TIME vs DT_LO DT_HI
      set "M_DT=1"
      if defined USE_DT if "%%%V_DATE% %%%V_TIME%" LSS "%DT_LO%" set "M_DT="
      if defined USE_DT if "%%%V_DATE% %%%V_TIME%" GTR "%DT_HI%" set "M_DT="

      rem output
      if defined M_FMT if defined M_TAB if defined M_IP if defined M_STORE if defined M_SCR if defined M_DT (
        set /a HIT+=1
        echo(%%L
      )
    )
  )

  chcp %OLDCP% >nul
)
exit /b 0


rem ============================================================
rem  :show_result  件数と出力先を表示する
rem ============================================================
:show_result
echo ------------------------------------------
echo 対象ファイル : %NFILE% 件
if defined F_ACT (
  echo 照合行数     : %TOTAL% 行（-act で絞り込んだ後の行数）
) else (
  echo 照合行数     : %TOTAL% 行
)
echo 抽出行数     : %HIT% 行
if not %BAD%==0 echo 形式不一致   : %BAD% 行（項目数不足のためスキップ）
echo 出力         : %OUT%  [%F_ENCODING%]
exit /b 0


rem ============================================================
rem  :cleanup  一時ファイルを削除する
rem ============================================================
:cleanup
if defined PAT del "%PAT%" >nul 2>&1
exit /b 0


rem ============================================================
rem  :usage  ヘルプを表示する
rem  [CHG-1] オプションを追加・名前変更したら、ここの説明も直す
rem ============================================================
:usage
echo 使い方:
echo   logfilter_cmd.bat -i [入力] [-o 出力] [抽出条件...] [-encoding sjis/utf8]
echo.
echo 入力/出力:
echo   -i              入力ファイル / フォルダ / ワイルドカード（カンマ区切りで複数可）
echo                   フォルダ指定時は配下の *.log と *.txt が対象
echo   -o              出力ファイル（省略時: カレントに result_日時.log）
echo   -encoding       入力ログの文字コード sjis（既定）/ utf8
echo                   出力も同じ文字コードになります
echo.
echo 抽出条件（指定したものすべてに一致する行を出力）:
echo   -startDateTime  開始日時。この日時以降を抽出（指定した日時を含む）
echo   -endDateTime    終了日時。この日時までを抽出（指定した日時を含む）
echo                   どちらも "yyyy/MM/dd HH:mm:ss.fff" の形でミリ秒まで指定
echo                   両方指定するとその期間、片方だけならもう一方は制限なし
echo   -tabletNo       端末番号    ┐ 完全一致（大文字小文字は区別しない）
echo   -ip             IPアドレス  │ カンマ区切りで複数指定するといずれかに一致
echo   -storeCd        店舗コード  │   例) -tabletNo "T001,T002"
echo   -screenId       画面ID      ┘
echo   -act            動作内容（部分一致。値は1つだけ）
echo   -h              このヘルプ
echo.
echo 終了コード: 0=抽出あり / 1=該当なし / 2=エラー
echo.
echo 例:
echo   logfilter_cmd.bat -i C:\logs -tabletNo T001 -startDateTime "2026/12/21 10:00:00.000"
echo   logfilter_cmd.bat -i app.log -encoding utf8 -ip 192.168.1.10 -act "エラー" -o out.log
exit /b 0
