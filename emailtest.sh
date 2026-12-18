#!/bin/bash

# Runs from a crontab to periodically send out a 'proof of life' email
#

VERSION="1.4"
scriptname="`basename $0`"
DEBUG=
temp_sensor_file="/etc/tempsensor"
send_option="0" # default to send an email
# option 1 is DEBUG just display result
# option 2 is copy to a file

# ===== function usage

function usage() {
   echo "Usage: $scriptname [-d] [-o <num>]" >&2
   echo "   -d          set debug flag"
   echo "   -o <num>    set option number"
   echo "               0  Send an email"
   echo "               1  Display locally only (same as debug)"
   echo "               2  Copy to depot file"
   echo
}

# ===== function debugecho
function dbgecho { if [ ! -z "$DEBUG" ] ; then echo "$*"; fi }

# ===== function read_i2c

function read_i2c() {
    temp_humid="$($HOME/my-venv/bin/python $HOME/my-venv/dev/i2c_gettemp.py)"
}


# ===== function read_gpio

function read_gpio() {

   # hack so Adafruit library can parse what hardware it's running
   # on
    if [ $(cat /proc/cpuinfo | grep Hardware | wc -l) != "1" ] ; then
        # sudo cat /proc/cpuinfo > /etc/cpuinfo
        # sudo echo -e "\nHardware       : BCM2709" >> /etc/cpuinfo
        cat /proc/cpuinfo | sudo tee /etc/cpuinfo >/dev/null
        echo -e "\nHardware       : BCM2709" | sudo tee -a /etc/cpuinfo >/dev/null

        sudo mount --bind /etc/cpuinfo /proc/cpuinfo
        echo "Mounted cpuinfo with Hardware info"
	# sudo umount /proc/cpuinfo
    fi

    temp_humid="$($HOME/my-venv/bin/python $HOME/my-venv/dev/gpio_gettemp.py)"
}

# ===== function factor_temp

function factor_temp() {

    degrees_celsius="$(echo $temp_humid | cut -d'=' -f2 | cut -d'*' -f1)"
    # debug
    # echo "degrees_celsius:$degrees_celsius"
    # $(echo "scale=2; $C * 9/5 + 32" | bc) to ensure precision.
	
     degrees_fahrenheit=$(echo "scale=2; $degrees_celsius * 9/5 + 32" | bc)
     # debug
     # echo "degrees_fahrenheit: $degrees_fahrenheit"
}

# ===== function temp_sensor

function temp_sensor() {

    exitcode=1
    
    # read external temperature sensor DHT11 or DHT22
    if [ "$linecnt" = "1" ] && [[ "$sensor_type" = "gpio" ]] ; then

        if [ -e $HOME/my-venv/dev ] ; then
	    read_gpio
	    factor_temp
	    exitcode=0
	else
	    echo "Virtual dev python directory not installed."
	fi
    elif [ "$linecnt" = "1" ] && [[ "$sensor_type" = "i2c" ]] ; then

	# echo "Try reading i2c buss"
	    is_i2c=$(raspi-config nonint get_i2c)
	    if [ $is_i2c = 0 ] ; then
	        echo "I2C enabled"
	        if [ -e $HOME/my-venv/dev ] ; then
        	    read_i2c
		    # debug
		    # echo "$temp_humid"
		    factor_temp
		    exitcode=0
	        else
	            echo "Virtual dev python directory not installed."
        	fi
	    else
	        echo "I2C NOT enabled"
	    fi
    else
        if [ "$linecnt" = "1" ] && [[ "$sensor_type" = "none" ]] ; then
	    echo "No temperature sensor installed"
	else
	    echo "Can not parse temperature sensor config file: $sensor_type"
	fi
    fi
    return $exitcode 
}

# ===== function send_to_remote
# 10.0.1.35 is IP address of host anacortes

function send_to_remote() {

    if [ "$my_subnet" = "10.0.1" ] ; then
        # Send to hostname anacortes
        send_to_addr="pi@10.0.1.35"
    elif  [ "$my_subnet" = "10.0.42" ] ; then
        # Send to hostname kielhaven
	send_to_addr="pi@10.0.42.154"
    else
        echo "Do not recognize subnet: $my_subnet"
    fi

    rsync -av -e ssh $depot_file $send_to_addr:/tmp
    dbgecho "Sending file to $send_to_addr"
    
    if [ "$?" -ne 0 ] ; then
        echo "Failed to copy $MSGFILE to $depot_file"
    fi
}

# ===== function build_depot_file

function build_depot_file() {

    # make file name of file rsync'd to this hosts /tmp directory
    remote_file=$(echo "$remote_host""_""$suffix.txt")

    dbgecho "DEBUG: about to concatenate files: /tmp/$remote_file to $depot_file"
    
    cat /tmp/$remote_file >> $depot_file
}

# ===== function separater_string

function seperater_string() {
    {
        echo
	echo "============================="
	echo
    } >> $depot_file
}

# ===== function concat_mail

function concat_mail() {

    # Build remote file name
    if [ "$my_subnet" = "10.0.1" ] ; then
        remote_host="tempchk2"
	
	seperater_string
	build_depot_file
    elif  [ "$my_subnet" = "10.0.42" ] ; then
        for remote_host in "tempchk1" "rpi5" "ke7kml" ; do
            echo $remote_host
	    
	    seperater_string
    	    build_depot_file
        done
    else
        echo "Do not recognize subnet: $my_subnet"
	exit 1
    fi

    
#    echo "DEBUG: remote file: /tmp/$remote_file, depot file $depot_file"
#    echo " == depot file contents"
#    cat $depot_file
    
    # Send an email using mutt & postfix
    mutt  -s "$subject" "$target" < "$depot_file"
    echo "mutt return: $?"
}

# ==== Main

# Create a temporary file
MSGFILE=$(mktemp /tmp/$scriptname.XXXXXX)

# Is mutt installed?

type -P mutt &>/dev/null
if [ $? -ne 0 ] ; then
  echo "$scriptname: Need to Install mutt package"
  exit 1
fi

# if there are any args then parse them
while [[ $# -gt 0 ]] ; do
   key="$1"

   case $key in
      -d|--debug)
        DEBUG=1
        echo "Set debug flag"
        ;;
      -o|--option)
        send_option="$2"
	shift # past argument
        # if (( $2 )) ; then
	
        if [ -n "$send_option" ] && [ "$send_option" -eq "$send_option" ] 2>/dev/null; then
	    dbgecho "option $send_option is a number"
	else
	    echo "option $send_option is NOT numeric"
	    usage
	    exit 1
	fi
	;;
      -v|--version)
        echo "version: $VERSION"
	exit 0
        ;;
      *)
	echo "Unknown command line option: $key"
	usage
	exit 1
	;;
   esac
shift # past argument or value
done


if [ -e $temp_sensor_file ] ; then
    # Parse temperature sensor config file

    linecnt=$(wc -l $temp_sensor_file | cut -d' ' -f1)
    sensor_type=$(cat $temp_sensor_file)
else
    linecnt=0
    sensor_type="none"
fi

# echo "DEBUG: lines in temperature sensor cfg file: $linecnt"
# echo "DEBUG: Contents of temperaature sensor cfg file: $sensor_type"


# is ax.25 support still in the kernel
#
# lsmod | grep -i ax25
# ls -l "/proc/net/ax25_calls"
# Check if kernel version is less than 7.1
# uname -r


subject="Test email from $(uname -n)"
target="basil@pacabunga.com"

if [ "$(uname -s)" = "Darwin" ]; then
    echo "Running on macOS"
fi

my_subnet="$(ip addr show dev eth0 | grep "inet " | grep -Po '(\d+\.){2}\d+' | head -1)"    

{
    # vcgencmd is Raspberry Pi only
    # convert to Fahrenheit, see dht11/dht11_temp.c
    # integer math,  f = ( (9 * celsius) + 160 ) / 5;
    c_temp="$(vcgencmd measure_temp | cut -d"=" -f2 | cut -d"'" -f1)"
    f_temp="$(echo $c_temp | cut -d'.' -f1)"
    f_temp_dec="$(echo $c_temp | cut -d'.' -f2)"

    if (( f_temp_dec >= 5 )) ; then
        ((f_temp++));
    fi
    f_temp=$(( ( 9 * f_temp +160 ) / 5 ));
    
    echo "$(date): version: $VERSION, host: $(hostname)"
    echo "CPU temp: $c_temp C, $f_temp F"
    temp_sensor
    retcode=$?
    # echo "DEBUG: temp_sensor ret code: $retcode"
    if [ $retcode -eq 0 ] ; then
        echo -n "Temp=$degrees_fahrenheit*F  "
        echo "$temp_humid"
    else
        echo "No temp sensor found"
    fi
    echo

    # Get Lan internete address
    # ip addr show dev eth0 | grep "inet " | grep -Po '(\d+\.){3}\d+' | head -1
    my_wlanip=$(ip a show | grep -i "inet " | grep -i "wlan0" | sed 's/^[[:space:]]*//' | cut -d ' ' -f2 | cut -d '/' -f1)
    my_lanip=$(ip route get 1.1 | awk '{print $7; exit}')

    external_ip=$(curl -s https://ifconfig.me)

    echo "Internal IP address: lan: $my_lanip, subnet: $my_subnet, WiFi: $my_wlanip"
    echo "External IP address: $external_ip"
    echo
    echo "Running on: $(uname -s), ver: $(cat /etc/*version), kernel ver: $(uname -r)"
    echo "$($HOME/bin/piver.sh)"

    disk_usage=$(df -h / | awk 'NR==2 {print $5}')
    echo "Disk usage: $disk_usage"

    # Watchdog timer
    RSTS_REG=$(vcgencmd get_rsts)

    REBOOT_CNT=$(last reboot | grep ^reboot | wc -l)
    UP_TIME="$(uptime -p)"
    echo
    echo "=== RSTS: $RSTS_REG, reboot count: $REBOOT_CNT, $UP_TIME"
    
    rsts_val=$(echo $RSTS_REG | cut -d'=' -f 2)
    if [ "$rsts_val" == "1000" ] ; then
        echo "restart due to a power-on reset"
    elif [ "$rsts_val" == "20" ] ; then
        echo "restart due to a watchdog reset"
    else
        echo "Check these bits: -$rsts_val- for restart reason"
    fi
    echo
    last reboot | head -n 5

} > $MSGFILE

# Debug mode only display generated MSG file
if [ ! -z "$DEBUG" ] ; then
    echo " ===== MSGFILE ====="
    cat "$MSGFILE"
    echo " ===== end MSGFILE ====="
fi

    case $send_option in
      0)
        # Send an email using mutt & postfix
        mutt  -s "$subject" "$target" < "$MSGFILE"
        echo "mutt return: $?"
      ;;
      1)
        # same as DEBUG
        cat $MSGFILE
      ;;
      2)
        # Copy to depot file
#	prefix=$(basename "$scriptname" .sh)
	prefix=$(hostname)
	suffix=$(date +"%H")
	depot_file=$(echo "/tmp/$prefix""_""$suffix.txt")
	dbgecho "DEBUG: Copying to file: $depot_file"
	
	cp "$MSGFILE" "$depot_file"
	if [ "$?" -ne 0 ] ; then
	    echo "Failed to copy $MSGFILE to $depot_file"
        fi

	if [ "$(hostname)" != "anacortes" ]  && [ "$(hostname)" != "kielhaven" ]  ; then
	    echo "Running as a remote"
	    send_to_remote
        else
	    echo "Running as anacortes"
	    concat_mail
	fi
      ;;
        
      *)
            echo "Undefined Argument: $send_option"
            usage
            exit 1
      ;;
    esac
    shift # past argument or value

if [ -e $MSGFILE ] ; then
    rm $MSGFILE
fi
