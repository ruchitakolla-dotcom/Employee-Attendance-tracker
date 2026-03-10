#!/bin/bash
CSV="attendance.csv"
WAGE=15
if [ ! -f $CSV ]; then
    echo "EmployeeID,Name,Date,CheckIn,CheckOut,HoursWorked,StressLevel,Late,Overtime" > $CSV
fi
grep -v '^$' "$CSV" > temp.csv && mv temp.csv "$CSV"

send_alert() {
    local message="$1"
    echo -e "\n ALERT  $message\n"
    paplay /usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga 2>/dev/null
}

check_in() {
    read -p "Enter EmployeeID: " emp_id
    read -p "Enter Name: " name
    date_today=$(date +%Y-%m-%d)
    if grep -q "^$emp_id,$name,$date_today" $CSV; then
        echo "Employee $emp_id already checked in today."
        return
    fi
    echo -n "Retype EmployeeID for stress detection: "
    start=$SECONDS
    read dummy
    end=$SECONDS
    duration=$((end - start))

    if [ "$dummy" != "$emp_id" ]; then
        stress="Stressed"
    elif [ $duration -lt 2 ]; then
        stress="Stressed"
    elif [ $duration -le 5 ]; then
        stress="Normal"
    else
        stress="Tired"
    fi
    checkin=$(date +%H:%M)
    hour=${checkin%%:*}
    minute=${checkin##*:}
    total_minutes=$((10#$hour*60 + 10#$minute))
    late_limit=$((9*60 + 15)) # 09:15 minutes
    if (( total_minutes > late_limit )); then
        late="Yes"
    else
        late="No"
    fi
    echo "$emp_id,$name,$date_today,$checkin,,,$stress,$late," >> $CSV
    echo "Check-In recorded for $emp_id at $checkin ($stress)"
    if [[ "$late" == "Yes" ]]; then
        send_alert "Employee $emp_id ($name) checked in late at $checkin"
    fi
    if [[ "$stress" == "Stressed" ]]; then
        send_alert "Employee $emp_id ($name) appears stressed during check-in"
    fi
}


check_out() {
    read -p "Enter EmployeeID to Check-Out: " emp_id
    date_today=$(date +%Y-%m-%d)
    checkout=$(date +%H:%M)
    awk -F, -v emp="$emp_id" -v co="$checkout" -v date="$date_today" 'BEGIN{OFS=","}
    $1==emp && $3==date {$5=co}1' $CSV > temp.csv && mv temp.csv $CSV
    awk -F, 'BEGIN{OFS=","}
    NR>1{
        if($4!="" && $5!=""){
            split($4, ci, ":"); split($5, co, ":");
            hours=(co[1]+co[2]/60)-(ci[1]+ci[2]/60);
            $6=sprintf("%.2f", hours);
            $9=(hours>8?"Yes":"No")
        }
    }1' $CSV > temp.csv && mv temp.csv $CSV

    echo "Check-Out recorded for $emp_id at $checkout"
    overtime=$(awk -F, -v emp="$emp_id" -v d="$date_today" '($1==emp && $3==d){print $9}' $CSV)
    name=$(awk -F, -v emp="$emp_id" -v d="$date_today" '($1==emp && $3==d){print $2}' $CSV)
    if [[ "$overtime" == "Yes" ]]; then
        send_alert "Employee $emp_id ($name) worked overtime today"
    fi
}

late_report() {
    echo "Late Employees:"
    awk -F, '$8=="Yes" && $1!="" && $2!="" {print $1","$2","$3",LATE"}' $CSV
}

generate_payroll() {
    echo "Payroll:"
    awk -F, -v rate=$WAGE 'BEGIN{OFS=","; print "EmployeeID,Name,HoursWorked,Pay"}
    NR>1 && $1!="" && $2!="" {
        hours[$1]+=$6
        name[$1]=$2
    }
    END{
        for(emp in hours) print emp,name[emp],hours[emp],sprintf("%.2f",hours[emp]*rate)
    }' $CSV
}

monthly_summary() {
    read -p "Enter Month (YYYY-MM): " month
    echo "Monthly Attendance Summary for $month"
    awk -F, -v month="$month" 'BEGIN{OFS=","; print "EmployeeID,Name,TotalHours,OvertimeDays,Normal,Tired,Stressed"}
    $3 ~ month && $1!="" && $2!="" {
        hours[$1]+=$6
        overtime[$1]+=( $9=="Yes"?1:0 )
        normal[$1]+=( $7=="Normal"?1:0 )
        tired[$1]+=( $7=="Tired"?1:0 )
        stressed[$1]+=( $7=="Stressed"?1:0 )
        name[$1]=$2
    }
    END{
        if(length(hours)==0) print "No records found"
        else for(emp in hours) print emp,name[emp],hours[emp],overtime[emp],normal[emp],tired[emp],stressed[emp]
    }' $CSV
}

overtime_report() {
    echo "Overtime Employees:"
    awk -F, '$9=="Yes" && $1!="" && $2!="" {print $1","$2","$3",OVERTIME"}' $CSV
}

stress_summary() {
    echo "Stress Summary:"
    awk -F, 'NR>1 && $7!=""{count[$7]++} END{for(s in count) print s","count[s]}' $CSV
}

while true; do
    echo ""
    echo "1) Check-In"
    echo "2) Check-Out"
    echo "3) Late Report"
    echo "4) Payroll"
    echo "5) Monthly Summary"
    echo "6) Overtime Report"
    echo "7) Stress Summary"
    echo "8) Exit"
    read -p "Choose an option: " option

    case $option in
        1) check_in ;;
        2) check_out ;;
        3) late_report ;;
        4) generate_payroll ;;
        5) monthly_summary ;;
        6) overtime_report ;;
        7) stress_summary ;;
        8) exit ;;
        *) echo "Invalid option" ;;
    esac
done
