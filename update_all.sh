#!/opt/homebrew/bin/bash
DEBUG=

# my_subnet="$(ip addr show dev en0)"
#echo "DEBUB 1: $my_subnet"

# ifconfig en0 | grep "inet " | tr -s ' \t' ' ' | cut -d' ' -f3
# my_subnet="$(ip addr show dev en0 | grep "inet " | head -1)"

declare -A kielnet=(
    [kielhaven]="pi@10.0.42.241"
    [ke7kml]="pi@10.0.42.154"
    [rpi5]="gunn@10.0.42.188"
    [tempchk1]="gunn@10.0.42.245"
)

declare -A anacnet=(
    [anacortes]="pi@10.0.1.35"
    [tempchk2]="gunn@10.0.1.51"    
)

if [ ! -z "$DEBUG" ] ; then
    echo "array test for kielhaven: ${kielnet[kielhaven]}"
    echo "array test for anacortes: ${anacnet[anacortes]}"
fi

my_subnet=$(ifconfig en0 | grep "inet " | tr -s ' \t' ' ' | cut -d' ' -f3 |  rev | cut -d'.' -f2- | rev)

if [ "$my_subnet" = "10.0.1" ] ; then
        echo
        echo " === Send to all hostnames on anacortes subnet $my_subnet"
	echo
        for hostname in "${!anacnet[@]}" ; do
            if [ ! -z "$DEBUG" ] ; then	    
                echo -n "key  : $hostname "
                echo "value: ${anacnet[$hostname]}"
	        echo "Sending to: ${anacnet[$hostname]}:tmp"
	    fi
            rsync -av -e ssh emailtest.sh "${anacnet[$hostname]}:tmp"
        done
	
    elif  [ "$my_subnet" = "10.0.42" ] ; then
        echo
        echo " === Send to all hostnames on kielnet subnet"
	echo
        for hostname in "${!kielnet[@]}" ; do
            if [ ! -z "$DEBUG" ] ; then	    
                echo -n "key  : $hostname "
                echo "value: ${kielnet[$hostname]}"
	        echo "Sending to: ${kielnet[$hostname]}:tmp"
            fi
            rsync -av -e ssh emailtest.sh "${kielnet[$hostname]}:tmp"
        done
	
    else
        echo "Do not recognize subnet: $my_subnet"
    fi

