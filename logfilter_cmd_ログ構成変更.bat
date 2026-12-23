@echo off
rem ============================================================
rem  logfilter_cmd.bat  ログ抽出バッチ
rem
rem  ■何をするバッチか
rem    ログファイルを1行ずつ読み、指定した条件に合う行だけを別ファイルに書き出す。
rem
rem  ■ログ形式（1行 = 1件、項目はスペースまたはタブ区切り）
rem    日付 時刻 ログレベル IPアドレス 店舗コード 端末番号 [画面No] [コンポーネントID] 操作内容
rem    例: 2026/12/21 10:15:30.123 INFO 192.168.1.10 S0101 T001  [SCR004] [CMP-PAY01] 精算ボタン押下
rem    ・画面No とコンポーネントID は [ ] で囲まれている。
rem    ・項目の間のスペースが2つ以上続いても、1つの区切りとして扱う。
rem    ・操作内容は9番目以降の残り全部（スペースを含んでよい）。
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
rem    CHG-2 ログの項目の並び順・項目数が変わる → :scan_file
rem    CHG-3 項目で絞り込む条件を増やす → CHG-1 ＋ :scan_file
rem    CHG-4 ログの日時の形式が変わる → :prepare_datetime
rem    CHG-5 読み込むファイルの拡張子を変える → :run_extract
rem    CHG-6 扱える文字コードを増やす → :check_options
rem    CHG-7 出力ファイル名の既定値を変える → :default_output_name
rem ============================================================

rem  変数をこのバッチの中だけで使う。遅延環境変数は無効（ログ中の ! を守るため）
setlocal DisableDelayedExpansion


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
if /i "%OPT%"=="-logLevel"       set "KEY=F_LOG_LEVEL"
if /i "%OPT%"=="-ip"             set "KEY=F_IP"
if /i "%OPT%"=="-storeCd"        set "KEY=F_STORE_CD"
if /i "%OPT%"=="-tabletNo"       set "KEY=F_TABLET_NO"
if /i "%OPT%"=="-screenId"       set "KEY=F_SCREEN_ID"
if /i "%OPT%"=="-componentId"    set "KEY=F_COMPONENT_ID"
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
rem ログレベル（-logLevel）
set "F_LOG_LEVEL="
rem IPアドレス（-ip）
set "F_IP="
rem 店舗コード（-storeCd）
set "F_STORE_CD="
rem 端末番号（-tabletNo）
set "F_TABLET_NO="
rem 画面No（-screenId）
set "F_SCREEN_ID="
rem コンポーネントID（-componentId）
set "F_COMPONENT_ID="
rem 操作内容（-act）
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
set "CP_READ="
if /i "%F_ENCODING%"=="sjis" (set "CP=932"   & set "CP_READ=932")
if /i "%F_ENCODING%"=="utf8" (set "CP=65001" & set "CP_READ=437")

if not defined CP (
  echo [ERROR] -encoding は sjis か utf8 を指定してください。
  exit /b 1
)

rem  chcp の表示「現在のコード ページ: 932」から番号だけを取り出す
for /f "tokens=2 delims=:" %%c in ('chcp') do set /a OLDCP=%%c
exit /b 0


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
rem               （行全体を検索するので、操作内容以外の項目に含まれていても一致する）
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
chcp %CP% >nul
setlocal EnableDelayedExpansion
(echo(!F_ACT!)>"%PAT%"
endlocal
chcp %OLDCP% >nul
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
rem    format      … 8項目そろっているか（足りなければ形式不一致として数える）
rem    logLevel    … ログレベル c と比べる
rem    ip          … IPアドレス d と比べる
rem    storeCd     … 店舗コード e と比べる
rem    tabletNo    … 端末番号 f と比べる
rem    screenId    … 画面No g と比べる（[ ] の扱いは下の「括弧付きの項目」を参照）
rem    componentId … コンポーネントID h と比べる（同上）
rem    datetime    … 日付 a と時刻 b をつなげて、下限より前・上限より後なら外す
rem    output      … 目印がすべて残っている行だけ、元の行をそのまま出力する
rem
rem  ■1行の判定方法
rem    1行をスペース・タブで区切り、a～i の変数に入れる（tokens=1-8* の意味）。
rem      a=日付  b=時刻  c=ログレベル  d=IP  e=店舗コード  f=端末番号
rem      g=画面No  h=コンポーネントID  i=操作内容（9番目以降の残り全部）
rem    条件ごとに「一致したか」の目印 M_xxx を作る。
rem      条件が未指定なら最初から一致扱い（1）にしておく。
rem      指定値はカンマ区切りで複数書けるので、for で1つずつ比べる。
rem    最後に、目印がすべて残っている行だけを出力する。
rem
rem  ■括弧付きの項目（画面No・コンポーネントID）
rem    ログには [SCR004] のように [ ] 付きで書かれている。
rem    指定値は SCR004 と [SCR004] のどちらでも一致するように、次の2通りで比べる。
rem      1. 項目そのまま（[SCR004]）と比べる
rem      2. for /f の delims=[] で括弧を取り除いた値（SCR004）と比べる
rem
rem  [CHG-2] 項目の並びが変わったら、a～i の対応と各判定の変数を直す。
rem          項目数が増えたら tokens の数字も増やす（例: 9項目＋残りなら 1-9*）
rem  [CHG-3] 条件を増やすときは、判定の3行を1組コピーして書き換え、
rem          最後の if defined の並びにも目印を追加する
rem ============================================================
:scan_file
if /i "%~1"=="%OUT%" exit /b 0
set /a NFILE+=1

chcp %CP_READ% >nul
(
  for /f "delims=" %%L in ('%SRC% "%~1"') do (
    set /a TOTAL+=1

    for /f "tokens=1-8*" %%a in ("%%L") do (
      rem format
      set "M_FMT=1"
      if "%%h"=="" (
        set "M_FMT="
        set /a BAD+=1
      )

      rem logLevel : F_LOG_LEVEL vs c
      set "M_LVL="
      if not defined F_LOG_LEVEL set "M_LVL=1"
      for %%v in (%F_LOG_LEVEL%) do if /i "%%c"=="%%~v" set "M_LVL=1"

      rem ip : F_IP vs d
      set "M_IP="
      if not defined F_IP set "M_IP=1"
      for %%v in (%F_IP%) do if /i "%%d"=="%%~v" set "M_IP=1"

      rem storeCd : F_STORE_CD vs e
      set "M_STORE="
      if not defined F_STORE_CD set "M_STORE=1"
      for %%v in (%F_STORE_CD%) do if /i "%%e"=="%%~v" set "M_STORE=1"

      rem tabletNo : F_TABLET_NO vs f
      set "M_TAB="
      if not defined F_TABLET_NO set "M_TAB=1"
      for %%v in (%F_TABLET_NO%) do if /i "%%f"=="%%~v" set "M_TAB=1"

      rem screenId : F_SCREEN_ID vs g, with and without brackets
      set "M_SCR="
      if not defined F_SCREEN_ID set "M_SCR=1"
      for %%v in (%F_SCREEN_ID%) do if /i "%%g"=="%%~v" set "M_SCR=1"
      for /f "delims=[]" %%S in ("%%g") do for %%v in (%F_SCREEN_ID%) do if /i "%%S"=="%%~v" set "M_SCR=1"

      rem componentId : F_COMPONENT_ID vs h, with and without brackets
      set "M_CMP="
      if not defined F_COMPONENT_ID set "M_CMP=1"
      for %%v in (%F_COMPONENT_ID%) do if /i "%%h"=="%%~v" set "M_CMP=1"
      for /f "delims=[]" %%S in ("%%h") do for %%v in (%F_COMPONENT_ID%) do if /i "%%S"=="%%~v" set "M_CMP=1"

      rem datetime : a b vs DT_LO DT_HI
      set "M_DT=1"
      if defined USE_DT if "%%a %%b" LSS "%DT_LO%" set "M_DT="
      if defined USE_DT if "%%a %%b" GTR "%DT_HI%" set "M_DT="

      rem output
      if defined M_FMT if defined M_LVL if defined M_IP if defined M_STORE if defined M_TAB if defined M_SCR if defined M_CMP if defined M_DT (
        set /a HIT+=1
        echo(%%L
      )
    )
  )
)
chcp %OLDCP% >nul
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
echo   -logLevel       ログレベル        ┐ 完全一致（大文字小文字は区別しない）
echo   -ip             IPアドレス        │ カンマ区切りで複数指定するといずれかに一致
echo   -storeCd        店舗コード        │   例) -tabletNo "T001,T002"
echo   -tabletNo       端末番号          │
echo   -screenId       画面No            │ 画面No・コンポーネントIDは [ ] なしでも
echo   -componentId    コンポーネントID  ┘ [ ] 付きでも指定できる
echo   -act            操作内容（部分一致。値は1つだけ）
echo   -h              このヘルプ
echo.
echo 終了コード: 0=抽出あり / 1=該当なし / 2=エラー
echo.
echo 例:
echo   logfilter_cmd.bat -i C:\logs -tabletNo T001 -startDateTime "2026/12/21 10:00:00.000"
echo   logfilter_cmd.bat -i app.log -encoding utf8 -logLevel ERROR -screenId SCR004 -o out.log
exit /b 0
