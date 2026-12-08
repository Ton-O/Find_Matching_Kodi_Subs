#!/bin/bash
# call this script as follows:
# Find_Subtitles_For_KODI.sh OpenSubtitlesUser=xxx OpenSubtitlesPasswd=xxx DEBUG=true TRACE=true   $(pwd)
#
# This will get current directory, determines TVShow and processes all files in the directory to search for subtitles on OpenSubtitles.com
# Alternatively, pass a filename as argument, it will resolve only that file   
# Prereq: 
#   a mounted directory called Subtitles (on MacOS that will be /Volumes/Subtitles). If your subtitles folder is named differently, change the variable global_SRT_Path below to it 
#   Directory names that comply to this naming scheme: "DIR", with  subdirs named "Sxx"  
global_DEBUG=
global_TRACE=

# --- Configuration ---
global_SRT_Path="/Volumes/Subtitles"                       # HARD coded path where subtitles are (and will be) stored
global_Video_Extensions="webm mkv flv vob ogv ogg rrc gifv mng mov avi qt wmv yuv rm asf amv mp4 m4p mpg mp2 mpeg mpe mpv m4v svi 3gp 3g2 mxf roq nsv flv f4v f4p f4a f4b mod"
global_API_Key="qo2wQs1PXwIHJsXvIiWXu1ZbVjaboPh6"          # The AP{I-kjey for Opensubtitles API}
global_User_Agent="MijnApp v1.0"                           # OpenSubtitles requires a User-Agent
global_Authentication_Done=""                                        # start with non-authenticated Opensubtitles
global_OpenSubtitlesUser=
global_OpenSubtitlesPasswd=
global_Season_Info=

global_Season=
global_Episode=
global_Result=
global_File_ID=
global_Auth_Token=
global_OpenSubtitles_Base_URL=
global_found_Release=
global_InputParm=
global_TVShowName=
global_TVShow_TMDB_ID=
global_TVShow_TMDB_ID_Found=""

global_Error_Okay_nr=0
global_Error_Okay="Okay"
global_Error_Exact_nr=1
global_Error_Exact="exact match downloaded"
global_Error_Non_specific_nr=2
global_Error_Non_specific="=> Non-specific release group SRT"
global_Error_Renamed_nr=4
global_Error_Renamed="==> Srt renamed"
global_Error_Searched_in_OS_Not_found_nr=8
global_Error_Searched_in_OS_Not_found="========> Search OpenSubtitles for SRT but not found"
global_Error_Searched_in_OS_Alternative_Lang_found_nr=9
global_Error_Searched_in_OS_Alternative_Lang_found="========> SRT found, but only alternative language; not downloaded"

global_Error_Nofound_no_OS_nr=12
global_Error_Nofound_no_OS="========> No SRT found and cannot access OpenSubtitles (no global_OpenSubtitlesUser or OpenSubtitlesPasswd given)"
global_Error_DownloadFail_nr=14
global_Error_DownloadFail="========> SRT found, but download from OpenSubitles failed; retry this download later"

global_Error_Nofound_NoKODI_TMDBID_nr=16
global_Error_Nofound_NoKODI_TMDBID="=> KODI Doesn;t show a TMDBId; cannot query OpenSubtitles"
global_Error_Nofound_NoKODI_nr=18
global_Error_Nofound_NoKODI="=> No subtitle available already and KODI doesn't recognise path $TV_Show as a TV-show"
global_Error_Nofound_NoKODI_By_Filename_nr=20
global_Error_Nofound_NoKODI_By_Filename="=> No subtitle available already and KODI doesn't recognise filename $TV_Show as a TV-show"


if [ "$1" == "TRACE" ]; then
    echo "<><><><> TRACE Starting PGM"
    global_TRACE="TRUE"
    global_DEBUG="TRUE"
    shift
else
    if [ "$1" == "DEBUG" ]; then
    echo "<><><><> DEBUG Starting PGM"
        global_TRACE=
        global_DEBUG="TRUE"
        shift
    fi
fi
#    First declare all functions 
# Cleanup filename (replace  non-alnum by ?)
replace_non_alnum() {
    echo "$1" | sed 's/[^[:alnum:]]/?/g'
}

# Main function to find correct SRT, rename if needed and try to download if nothing found so far.
get_srt() {
    local tv_show="$1"
    local season="$2"
    local episode="$3"
    local target_name="$4"
    
    local target_srt="${global_SRT_Path}/${target_name}.srt"
    
    if [ -n "$global_DEBUG" ]; then
        echo "<><><><> global_DEBUG get_srt"
    fi

    # Check if SRT already exists
    if [ -f "$target_srt" ]; then
        return $global_Error_Okay_nr # SrtAlreadyExists
    fi


    # Find all SRT files containing the name of the TV  show
    # Use 'find' with case-insensitive search

    if [ -z "$Cached_SRT_files" ]; then
        if [ -n "$global_DEBUG" ]; then
            echo "<><><><> global_DEBUG Loading cache with all local SRT-files that match the showname"
            echo "<><><><> global_DEBUG find $global_SRT_Path -maxdepth 1 -iname *${tv_show}*.srt" 
        fi  
        Cached_SRT_files=$(find "$global_SRT_Path" -maxdepth 1 -iname "*${tv_show}*.srt")
    fi

    while IFS= read -r srt_file; do
        [ -z "$srt_file" ] && continue
        
        local srt_base=$(basename "$srt_file")
        local srt_info
        find_season_info "$srt_base"
        if [ -n "$global_TRACE" ]; then
          echo "<><><><> global_TRACE $global_Season_Info versus $season $episode $target_name"
        fi
        if [ -n "$global_Season_Info" ]; then
            read s_srt e_srt <<< "$global_Season_Info"
            if [ "$s_srt" == "$season" ] && [ "$e_srt" == "$episode" ]; then
                if [ -n "$global_TRACE" ]; then
                    echo "<><><><> global_TRACE match, mv it"
                fi
                # Gevonden! Hernoemen
                echo $srt_file $target_srt 
                mv "$srt_file" "$target_srt"
                return $global_Error_Renamed_nr # SrtMoved
            fi
        fi
    done <<< "$Cached_SRT_files"
    return $global_Error_Searched_in_OS_Not_found_nr # SrtNotFound
}

function Process_A_VideoFile {
        #Filename=$(basename "$File_Path")
        Filename=$(basename "$1")
        #echo "In Process_A_VideoFile $Filename"

        Ext="${Filename##*.}"
        Filename_No_Ext="${Filename%.*}"
        
        # Check for known video extensions
        Is_Video=false
        Lowcase_Extension=$(echo "$Ext" | tr '[:upper:]' '[:lower:]')
        
        case " $global_Video_Extensions " in
            *" $Lowcase_Extension "*)
                Is_Video=true
                ;;
        esac
        if [ "$Is_Video" = true ]; then
            find_season_info "$Filename"            
            if [ -n "$global_Season_Info" ]; then
                read global_Season global_Episode <<< "$global_Season_Info"

                Output_Rec="$TV_Show - Episode S${global_Season}E${global_Episode}"
                get_srt "$TV_Show_masked" "$global_Season" "$global_Episode" "$Filename_No_Ext"
                Result=$?

                if [ "$Result" == "$global_Error_Searched_in_OS_Not_found_nr" ]; then   # No subtitle found
                    if [ "$OpenSubtitlesAuth" == "true" ]; then 
                        MissingSubtitle "$TV_Show" "$global_Season" "$global_Episode" "$Filename_No_Ext" "$Filename"
                    Result=$?
                    else
                        Result=$global_Error_Nofound_no_OS_nr
                    fi
                fi
                case $Result in
                    $global_Error_Okay_nr)                     echo "$Output_Rec    $global_Error_Okay";;
                    $global_Error_Exact_nr)                    echo "$Output_Rec    $global_Error_Exact; $OpenSubtitlesRemaining remaining downloads";;
                    $global_Error_Non_specific_nr)             echo "$Output_Rec    $global_Error_Non_specific (${global_found_Release}) downloaded; $OpenSubtitlesRemaining remaining downloads";;
                    $global_Error_Renamed_nr)                  echo "$Output_Rec    $global_Error_Renamed";;
                    $global_Error_Searched_in_OS_Not_found_nr) echo "$Output_Rec    $global_Error_Searched_in_OS_Not_found";;
                    $global_Error_Searched_in_OS_Alternative_Lang_found_nr) echo "$Output_Rec    $global_Error_Searched_in_OS_Alternative_Lang_found";;
                    $global_Error_Nofound_no_OS_nr)            echo "$Output_Rec    $global_Error_Nofound_no_OS";;
                    $global_Error_DownloadFail_nr)             echo "$Output_Rec    $global_Error_DownloadFail";;
                    $global_Error_Nofound_NoKODI_TMDBID_nr)    echo "$Output_Rec    $global_Error_Nofound_NoKODI_TMDBID_nr";;
                    $global_Error_Nofound_NoKODI_nr)           echo "$Output_Rec    $global_Error_Nofound_NoKODI";;
                    $global_Error_Nofound_NoKODI_By_Filename_nr) echo "$Output_Rec    $global_Error_Nofound_NoKODI_By_Filename";;
                    *) echo "$Output_Rec    ==========> Error occurred ${Result}" ;;
                esac
            else
                echo "Cannot establish Season Info for: $Filename"
            fi
        fi

}

function Main {
    if [ -n "$global_DEBUG" ]; then
        echo "<><><><> global_DEBUG Main"
    fi
# --- Main Script ---
    # Use argument or fallback to a debug path
    local Filename
    local Ext
    local Filename_No_Ext
    local Filename_Masked_No_Ext
    local Stripped_Path
    local TV_Show
    local Cached_SRT_files
    local Output_Rec
    local Result
    local File_Path
    local Is_Video
    local Low_Extension
    Target="${global_InputParm:-/Volumes/Media/Videos/Unforgotten/}"

    # Get the name of the TV Show from the map name = removed; done now in its own function
    Stripped_Path="${Target%/}"
    TV_Show=$global_TVShowName
    TV_Show_masked=$(echo "$TV_Show"| sed 's/[^[:alnum:]]/*/g' )
    Cached_SRT_files=""                                  # empty temporary cache of SRT-files as we have a new directory. 

    if [  -f "$Target" ]; then
        echo "Warning: Input parm is a file, only processing this file: $Target"
        Process_A_VideoFile "$Target"
        return 
    fi
    if [ ! -d "$Target" ]; then
        echo $?
        echo "Error: directory could not be found: $Target"
        exit 1
    fi

    echo "Processing all files in $Target for TVShow $global_TVShowName"



    if [ -n "$global_DEBUG" ]; then
        echo "<><><><> global_DEBUG Main; find all srt with find $Target -type f "
    fi    

    # find all files in directory
    find "$Target" -type f | sort | while read File_Path; do
    # find "$Target" -type f | while read -r File_Path; do
        Process_A_VideoFile "$File_Path"

    done
}

function MissingSubtitle {
    local TV_Show="$1" 
    local global_Season="$2" 
    local global_Episode="$3" 
    local Filename_No_Ext="$4"
    local Filename="$5"
    local Result

    if [ -n "$global_DEBUG" ]; then
        echo "<><><><> global_DEBUG MissingSubtitle"
    fi    
    TVShowName=$(echo "$TV_Show" |tr '[:upper:]' '[:lower:]')
    TVShowMaskedName=$(echo "$TVShowName" | sed 's/[^[:alnum:]]/+/g' )
    if [ -z "$global_TVShow_TMDB_ID_Found" ]; then                              # An empty global_TVShow_TMDB_ID_Found will only occur the first time we're here; use to initialize 

        if ! command -v mysql >/dev/null 2>&1; then
        # Only running on MacOS, we try brew-=path
        if [[ "$OSTYPE" == "darwin"* ]] && command -v brew >/dev/null 2>&1; then
                BREW_MYSQL_PATH="$(brew --prefix mysql-client 2>/dev/null)/bin"
                echo "Running MacOS with brewed mysql, adjusting PATH variable with $BREW_MYSQL_PATH"
                export PATH="$BREW_MYSQL_PATH:$PATH"
            fi
        fi

        # Check finally if we can use ms-sql
        if ! command -v mysql >/dev/null 2>&1; then
            echo "Error: mysql-client is not installed or undetectable."
            exit 1
        fi
        ## Below, we have a new strategy: 
        ## it's a two step approach
        ## if a decent filename length is given, we try to lookup the TMDB-id by using the filename; kodi registers the same filename 
        ## if not, we look it up based on the directory name; this is the old approach, but failed sometimes if strange chars are present in it
        ##
        if [ ${#Filename} -ge 11 ] ; then   ## long enough to get a specific entry via KODI-SQL?
            GetTVSHOWINF_From_KodiDB_By_Filename "$TVShowMaskedName" "$TVShowName" "$Filename"
        else
            GetTVSHOWINF_From_KodiDB "$TVShowMaskedName" "$TVShowName"
        fi
        Result=$?
        if [ "$Result" != "$global_Error_Okay_nr" ]; then
            global_TVShow_TMDB_ID_Found="FALSE";
            return "$Result"
        else
            global_TVShow_TMDB_ID_Found="TRUE";
        fi
        global_TVShow_TMDB_ID_Found="TRUE";
    fi
    if [  "$global_TVShow_TMDB_ID_Found" == "TRUE" ]; then
        DoOpenSubtitles "$TV_Show" "$TVShowMaskedName" "$global_Season" "$global_Episode" "$Filename_No_Ext"
        return $?
    else
        return $global_Error_Nofound_NoKODI_nr
    fi

}

function find_season_info() {
    if [ -n "$global_DEBUG" ]; then
        echo "<><><><> global_DEBUG find_season_info"
    fi

    local filename=$(echo "$1" | tr '[:upper:]' '[:lower:]')
    # Match s01e01, s1e1, s01x01, etc.
    global_Season_Info=""
    local s
    local e
    if [[ $filename =~ (s?([0-9]{1,2})[ex]([0-9]{1,2}))|(([0-9]{2})[\. ]([0-9]{2})) ]]; then
    
        if [[ -n ${BASH_REMATCH[2]} ]]; then
            # Match gevonden in de eerste groep (met s/e/x)
            s="${BASH_REMATCH[2]}"
            e="${BASH_REMATCH[3]}"
        else
            # Match gevonden in de tweede groep (alleen cijfers met punt/spatie)
            s="${BASH_REMATCH[5]}"
            e="${BASH_REMATCH[6]}"
        fi

        printf -v global_Season_Info "%02d %02d" "$((10#$s))" "$((10#$e))"
    fi

}

function GetTVSHOWINF_From_KodiDB_By_Filename() {
    local TVShow="$2"
    local Filename="$3"
    local RC
    #local DB_HOST="192.168.73.22"  # these DB-values are now placed in ~/.my.conf
    #local DB_USER="kodi"
    #local DB_PASS="kodi"
    #local DB_NAME="MyVideos131"
    local JSON_String
    ESCAPED_Filename="${Filename//\'/\\\'}"
    if [ -n "$global_DEBUG" ]; then
        echo "<><><><> global_DEBUG GetTVSHOWINF_From_KodiDB_By_Filename"
        echo "<><><><> global_DEBUG mysql --defaults-file=~/.my.conf --default-character-set=utf8mb4 -N -s -e SELECT t.c00,t.c10 FROM files f JOIN path p ON f.idPath = p.idPath JOIN episode e ON f.idFile = e.idFile JOIN tvshow t ON e.idShow = t.idShow WHERE f.strFileName COLLATE utf8mb3_unicode_ci LIKE '$ESCAPED_Filename%';"
    fi  

# Recover macOS diakritics coding (NFD -> NFC)
CLEAN_FILENAME=$(echo -n "$ESCAPED_Filename" | iconv -f UTF-8-MAC -t UTF-8)

# Execute SQL with options  -N (nmo headers) and -B (batch/tab mode)
RESULT=$(mysql --defaults-file=~/.my.conf --default-character-set=utf8mb4 -N -B -e "
SELECT t.c00, t.c10 
FROM files f 
JOIN path p ON f.idPath = p.idPath 
JOIN episode e ON f.idFile = e.idFile 
JOIN tvshow t ON e.idShow = t.idShow 
WHERE f.strFileName COLLATE utf8mb3_unicode_ci LIKE '${CLEAN_FILENAME}%';")

if [ $? -ne 0 ]; then
    echo "Error connecting to the database."
    exit 4
fi

# Check result and see if any records were returned
if [ -z "$RESULT" ]; then
    echo "Fout: Query leverde 0 resultaten op in Bash."
fi

# Split columns by means ofd TAB-delimiter
IFS=$'\t' read -r SHOW_NAME SHOW_DESC <<< "$RESULT"

# Trim content
SHOW_NAME=$(echo "$SHOW_NAME" | xargs)
SHOW_DESC=$(echo "$SHOW_DESC" | xargs)

if [ -n "$global_DEBUG" ]; then
    echo "Show found: $SHOW_NAME"
    echo "<><><><> global_DEBUG GetTVSHOWINF_From_KodiDB Result KODI-sql: $SHOW_DESC"
fi

# Stip XML-0tags that Kodi uses
JSON_String=$(echo "$SHOW_DESC" | sed -e 's/<episodeguide>//g' -e 's/<\/episodeguide>//g')

# Creat a vcalid JSON-obnjec t
VALID_JSON=$(echo "$JSON_String" | sed -E 's/([a-zA-Z0-9_]+):/ "\1":/g' | sed -E 's/:[[:space:]]*(tt[0-9]+)/: "\1"/g')

# Finally extract TMDB_ID
global_TVShow_TMDB_ID=$(echo "$VALID_JSON" | jq -r '.tmdb')

if [ -n "$global_DEBUG" ]; then
        echo "<><><><> global_DEBUG GetTVSHOWINF_From_KodiDB  Result KODI-sql: $JSON_String"
        echo "<><><><> global_DEBUG GetTVSHOWINF_From_KodiDB  TMDB is now: $global_TVShow_TMDB_ID"
    fi


    if [ -z "$global_TVShow_TMDB_ID" ]; then
        return $global_Error_Nofound_NoKODI_By_Filename_nr
    fi
    return $global_Error_Okay_nr
}

function GetTVSHOWINF_From_KodiDB() {
    local TVShow="$2"
    local RC
    #local DB_HOST="192.168.73.22"  # these DB-values are now placed in ~/.my.conf
    #local DB_USER="kodi"
    #local DB_PASS="kodi"
    #local DB_NAME="MyVideos131"
    local JSON_String
    ESCAPED_TVShow="${TVShow//\'/\\\'}"

    if [ -n "$global_DEBUG" ]; then
        echo "<><><><> global_DEBUG GetTVSHOWINF_From_KodiDB"
        echo "<><><><> global_DEBUG" mysql --defaults-file=~/.my.conf -N -s -e "SELECT c00, c10 FROM tvshow WHERE c00 = '${ESCAPED_TVShow}' LIMIT 1;"
    fi  

    #IFS=$'\t' read -r SHOW_NAME SHOW_DESC  <<< $(mysql --defaults-file=~/.my.conf -s -N  -e "SELECT c00, c10 FROM tvshow WHERE c00 = '${ESCAPED_TVShow}' LIMIT 1;")    
    RESULT=$(mysql --defaults-extra-file=~/.my.conf -s -N -e "SELECT c00, c10 FROM tvshow WHERE c00 = '${ESCAPED_TVShow}' LIMIT 1;")
    if [ $? -ne 0 ]; then
        echo "Error connecting to the database."
        exit 4
    fi
    IFS=$'\t' read -r SHOW_NAME SHOW_DESC <<< "$RESULT" 
    
    JSON_String=$(echo "$SHOW_DESC" | sed -e 's/<episodeguide>//g' -e 's/<\/episodeguide>//g')
    #TVDB=$(echo "$JSON_String" | jq -r '.tvdb')
    #IMDB=$(echo "$JSON_String" | jq -r '.imdb')
    global_TVShow_TMDB_ID=$(echo "$JSON_String" | jq -r '.tmdb')


if [ -n "$global_DEBUG" ]; then
        echo "<><><><> global_DEBUG GetTVSHOWINF_From_KodiDB  Result KODI-sql: $JSON_String"
        echo "<><><><> global_DEBUG GetTVSHOWINF_From_KodiDB  TMDB is now: $global_TVShow_TMDB_ID"
    fi


    if [ -z "$global_TVShow_TMDB_ID" ]; then
        
        return $global_Error_Nofound_NoKODI_nr
    fi
    return $global_Error_Okay_nr
}

function DoOpenSubtitles() {
    local TV_Show="$1" 
    local TVShowMaskedName="$2"
    local global_Season="$3" 
    local global_Episode="$4" 
    local Filename_No_Ext="$5"
    if [ -n "$global_DEBUG" ]; then
        echo "<><><><> global_DEBUG DoOpenSubtitles"
    fi  
    local preferredLanguage=true
    for searchLanguage in "nl" "en"; do
        SearchOpenSubtitles "$Filename_No_Ext" $global_Season $global_Episode "${TVShowMaskedName}" "$searchLanguage"
        if [[ "$global_File_ID" != "-1" ]]; then 
           break
        fi
        preferredLanguage=false
    done 

    if [[ "$global_File_ID" != "-1" ]]; then  
        if [[ $preferredLanguage == true ]]; then
            DownloadSubtitle  "${TV_Show%.*}" ${global_File_ID} "${Filename_No_Ext}" ""
            return $?
        else
            return $global_Error_Searched_in_OS_Alternative_Lang_found_nr
        fi
    fi
    return $global_Error_Searched_in_OS_Not_found_nr
    
} 

function Get_AUTH_Token {
    local Result
    local Status
    if [ -n "$global_DEBUG" ]; then
        echo "<><><><> global_DEBUG Get_AUTH_Token"
    fi  

    Result=$(curl -s -X POST "https://api.opensubtitles.com/api/v1/login" -H "Accept: application/json" -H "Api-Key: $global_API_Key" -H "Content-Type: application/json" -H "User-Agent: ${global_User_Agent}" -d '{"username": "'"$global_OpenSubtitlesUser"'", "password": "'"$global_OpenSubtitlesPasswd"'"}')
    Status=$(echo "$Result" | jq -r '.status'  2>/dev/null)
    if [ $? -ne 0 ]; then
        echo "======================>   Unknown error when authenticating via OpenSubtitles API: $Result   <======================"
        exit 4
    fi
    if [ "$Status" != "200" ]; then
        echo "======================>   Error $Status when authenticating via OpenSubtitles API: $Result   <======================"
        exit 4
    fi

    global_OpenSubtitles_Base_URL=$(echo "$Result" | jq -r '.base_url')
    global_Auth_Token=$(echo "$Result" | jq -r '.token')
    if [[ -z "$global_Auth_Token" ]]; then
        global_Authentication_Done="" 
        return
    fi
    global_Authentication_Done=true
}

function SearchOpenSubtitles() {
    local Filename="$1"
    local global_Season="$2"
    local global_Episode="$3"
    local TVShow="$4"
    local search_Language="$5"
    local OpenSubtitles_Release
    local Read_File_ID
    local Read_Filename
    local Read_Hearing_Impaired

    if [ -n "$global_DEBUG" ]; then
        echo "<><><><> global_DEBUG SearchOpenSubtitles"
    fi  

    local Matched=false
    local Found_Filename=""
    local Searching_Release

    global_File_ID=-1
    Searching_Release="${Filename##*[-_. ]}" 

    OpenSubtitles=$(curl -s -X GET -H "Api-Key:${global_API_Key}" -H "User-agent: ${global_User_Agent}" -H "Accept:application/json"  "https://api.opensubtitles.com/api/v1/subtitles?episode_number=${global_Episode}&languages=${search_Language}&machine_translated=include&parent_tmdb_id=${global_TVShow_TMDB_ID}&season_number=${global_Season}")

    if [ -n "$global_DEBUG" ]; then
        echo "<><><><> global_DEBUG SearchOpenSubtitles:" curl -s -X GET -H "Api-Key:${global_API_Key}" -H "User-agent: ${global_User_Agent}" -H "Accept:application/json"  "https://api.opensubtitles.com/api/v1/subtitles?episode_number=${global_Episode}&languages=${search_Language}&machine_translated=include&parent_tmdb_id=${global_TVShow_TMDB_ID}&season_number=${global_Season}"
        echo "<><><><> global_DEBUG SearchOpenSubtitles curl done: $OpenSubtitles"
    fi      

    while IFS="|" read -r Read_File_ID Read_Filename  Read_Hearing_Impaired; do
        OpenSubtitles_Release="${Read_Filename##*[-_.]}"
        if [[  "$Found_Filename" == "" ]]; then    #Grab the first subtitle, just in case no exact match on RELEASE-grpoup is found
            Found_Filename="$Read_Filename"
            global_File_ID="$Read_File_ID"
            global_found_Release=$OpenSubtitles_Release
            #echo "Grab the first subtitle; just in case: $Found_Filename $global_File_ID"
        fi
        if [ -n "$global_TRACE" ]; then
            echo "<><><><> global_TRACE SearchOpenSubtitles ${OpenSubtitles_Release,,}" = "${Searching_Release,,}" 
        fi
        OpenSubtitles_Release=$(echo "$OpenSubtitles_Release" | tr '[:upper:]' '[:lower:]')
        Searching_Release=$(echo "$Searching_Release" | tr '[:upper:]' '[:lower:]')
        if [ "${OpenSubtitles_Release}" = "${Searching_Release}" ]; then
            Found_Filename="$Read_Filename"
            global_File_ID="$Read_File_ID"
            Matched=true
            if [ "$Read_Hearing_Impaired" == "false" ]; then
                # We've got the release with no hearing_impaired; that's exactly what we want so stop the loop
                break
            fi
        fi
    done < <(echo "$OpenSubtitles" | jq -r '.data[]| "\(.attributes.files[].file_id)|\(.attributes.files[].file_name)|\(.attributes.hearing_impaired)"')
}

function DownloadSubtitle {
    #        
    local TV_Show="$1"
    local global_File_ID="$2"
    local Filename_No_Ext="$3"
    local Again=$4
    local Result

    if [ -n "$global_DEBUG" ]; then
        echo "<><><><> global_DEBUG DownloadSubtitle"
    fi      

     if [[ "$global_Authentication_Done" == "" ]]; then
         if [[ "$Again" != "" ]]; then
            echo "Could not get an Authentication token from Opensubtitles; aborting"
            exit $global_Error_Nofound_no_OS_nr
        fi 
        Get_AUTH_Token
        DownloadSubtitle  "${TV_Show%.*}" ${global_File_ID} "${Filename_No_Ext}" "TRUE"  # re-execute my self again, now hopefully with auth-token 
        return $?
    fi
    if [ -n "$global_DEBUG" ]; then
        echo "<><><><> global_DEBUG DownloadSubtitle with token"
    fi      

    if [ -n "$global_DEBUG" ]; then                            # show what curl is executed
        echo curl -s -X POST \
            https://$global_OpenSubtitles_Base_URL/api/v1/download \
            -H 'Accept: application/json' \
            -H "Api-Key: $global_API_Key" \
            -H "Authorization: Bearer $global_Auth_Token" \
            -H 'Content-Type: application/json' \
            -H "User-Agent: $global_User_Agent" \
            -d "{\"file_id\": $global_File_ID}"
    fi

    Result=$(curl -s -X POST \
        https://$global_OpenSubtitles_Base_URL/api/v1/download \
        -H 'Accept: application/json' \
        -H "Api-Key: $global_API_Key" \
        -H "Authorization: Bearer $global_Auth_Token" \
        -H 'Content-Type: application/json' \
        -H "User-Agent: $global_User_Agent" \
        -d "{\"file_id\": $global_File_ID}")

    if [ -n "$global_DEBUG" ]; then
        echo "<><><><> global_DEBUG DownloadSubtitle curl download done; Result: $Result"
    fi      

    OpenSubtitlesMessage=$(echo "$Result" | jq -r '.message')
    OpenSubtitlesRemaining=$(echo "$Result" | jq -r '.remaining')
    SubtitleDownloadURL=$(echo "$Result" | jq -r '.link')
    SubtitleDownloadfile_name=$(echo "$Result" | jq -r '.file_name')

    if [ -n "$global_DEBUG" ]; then
        echo "<><><><> global_DEBUG DownloadSubtitle jq done"
    fi       

    if [[ -n "$SubtitleDownloadURL" ]]; then
        Result=$(wget -q "${SubtitleDownloadURL}" -O "${global_SRT_Path}/${Filename_No_Ext}.srt")
        RC=$?
        if [ -n "$global_DEBUG" ]; then
            echo "<><><><> global_DEBUG DownloadSubtitle wget done Result: $Result"
            echo "<><><><> DEBUGwget -q \"${SubtitleDownloadURL}\" -O \"${global_SRT_Path}/${Filename_No_Ext}.srt\""
        fi           
        if [ "$RC" == "0" ]; then
            $(touch "${global_SRT_Path}/${Filename_No_Ext}.srt")
            #echo "Downloaded $SubtitleDownloadfile_name and saved as ${global_SRT_Path}/${Filename_No_Ext}.srt"
            if [ "$Matched" == "true" ]; then
                return $global_Error_Exact_nr           # signal Exact match was downloaded
            else
                return $global_Error_Non_specific_nr    # signal subtitle was downloaded, but no exact match
            fi
        else
            return $global_Error_DownloadFail_nr
        fi 
    else
        echo "******************** Could not get download-url from OpenSubtitles $Result"
        sleep 20s
        return $global_Error_Searched_in_OS_Not_found_nr
    fi
}

function  DetermineTVShowname {
    local lastpartOfPathlastDir
    lastpartOfPathlastDir=$(echo "$global_TVShowName" | grep -Eo '[^/]+/?$' | cut -d / -f1)
    if [[ $lastpartOfPathlastDir =~ ^([sS][0-9]{1,2}|[sS]pecials)$ ]]; then # are we somewhere in a season directory? Then we need to go up thew path.

        if [ -n "$global_DEBUG" ]; then
            echo "<><><><> global_DEBUG DetermineTVShowname going up to parent-dir $@"
        fi  
        global_TVShowName=$(echo "$global_TVShowName" |sed -e "s/\/[^\/]*$//")
        echo "<><><><> global_DEBUG DetermineTVShowname going up to parent-dir $global_TVShowName $@"

        DetermineTVShowname
        return
    fi
    global_TVShowName=$lastpartOfPathlastDir
    return


}


function CheckEnvironmentSetup {


    if [ -n "$global_DEBUG" ]; then
        echo "<><><><> global_DEBUG CheckEnvironmentSetup $@"
    fi  

    global_InputParm=""

    if [ ! -d "${global_SRT_Path}" ]; then
        echo "Subtitles directory (${global_SRT_Path}) does not exist. program aborted"
        exit 16
    fi
    

    while [[ $# -gt 0 ]]; do
        case "$1" in
            OpenSubtitlesUser=*)
                global_OpenSubtitlesUser="${1#*=}"
                shift
                ;;
            OpenSubtitlesPasswd=*)
                global_OpenSubtitlesPasswd="${1#*=}"
                shift
                ;;
            DEBUG=*)
                # Check of de waarde true is
                [[ "${1#*=}" == "true" || "${1#*=}" == "on" ]] && global_DEBUG=="TRUE"
                shift
                ;;
            TRACE=*)
                [[ "${1#*=}" == "true" || "${1#*=}" == "on" ]] && global_TRACE=="TRUE"
                shift
                ;;
            *)
                # a value that is unknown in this case, will automatically be used as the directoryname cintaining our TVShow.
                global_InputParm="$*"
                global_TVShowName=$global_InputParm
                # Break loop
                break
                ;;
        esac
    done

    if [[ "$global_OpenSubtitlesUser" == ""  || "$global_OpenSubtitlesPasswd" == "" ]]; then
        echo "======================>   Missing Environment variables OpenSubtitlesUser and OpenSubtitlesPasswd   <======================"
        OpenSubtitlesAuth="false"
    else
        OpenSubtitlesAuth="true"
    fi

    if [[ ! -f "$HOME/.my.conf" ]]; then
        echo "Missing configuration for KODI-database connection; we will continue but we cannot get enough info for accessing OpenSubtitles"  
        OpenSubtitlesAuth="false"
    fi
} 

#    Now start calling these functions a.k.a. the program 
if [ -n "$global_DEBUG" ]; then
    echo "<><><><> global_DEBUG Calling CheckEnvironmentSetup $@"
fi  
CheckEnvironmentSetup $@
if [ -n "$global_DEBUG" ]; then
    echo "<><><><> global_DEBUG Calling Main $@"
fi  
DetermineTVShowname
Main    # execute main loop
