# =============================================================================
# OPTIMIZED BASE TCL IVR SCRIPT W DTMF Menu & Direct Extension
# Author: Sergey Sergeev @2026
# License: Apache License, Version 2.0
# version 3
# =============================================================================


proc init { } {
# System initialization of the Cisco IOS service. We leave it empty.
}

# =============================================================================
# 1. PROCEDURE FOR CONFIGURING COMMON VARIABLES AND AUDIO CONSTANTS
# =============================================================================
proc setCallVars { } {
    global prompt; global numbers; global param

    set numbers(companyName)  [param read name]      

    puts "\n\n IVR - \[$numbers(companyName)\] Initialization of the call passport\n\n"

    set numbers(operator)     [param read operdn]    
    set numbers(prefix)       [param read prefix]    
    set numbers(lenToFix)     [param read length]    
    set numbers(go2GCC)       [param read go2GCC]    

    set numbers(userBuffer) ""       
    set numbers(keyForOperator) 5    
    set numbers(waitingTime)    20   
    set numbers(maxTry)         2    
    set numbers(currentTry)     0    
    set numbers(globalCC)       "0905555" 

# Safe collection of numbered patterns from the CLI
set numbers(savedPatternsList) [list]
set p_idx 1
while {1} {
    if {[catch {param read pattern($p_idx)} current_p]} { break }
    if {$current_p == ""} { break }
    lappend numbers(savedPatternsList) $current_p
    incr p_idx
}

if {[llength $numbers(savedPatternsList)] == 0} {
    if {![catch {param read pattern} legacy_p] && $legacy_p != ""} {
        set numbers(savedPatternsList) [split $legacy_p ","]
    }
}

puts "\n\n IVR - \[$numbers(companyName)\] List of patterns for validation: $numbers(savedPatternsList)\n\n"

set prompt(welcome)             [param read welcome]
set prompt(menu)                [param read menu]
set prompt(goodbye)             "bootflash:/ivr/prompts/goodbye.au"
set prompt(noWorkingTime)       "bootflash:/ivr/prompts/noWorkingTime.au"
set prompt(noWorkingTime0820)   "bootflash:/ivr/prompts/noWorkingTime0820.au"
set prompt(takeNumber)          "bootflash:/ivr/prompts/takeNumberAndSecretary.au"
set prompt(onHold)              "bootflash:/ivr/prompts/music-on-hold.au"
set prompt(busy)                "bootflash:/ivr/prompts/busy.au"
set prompt(noExist)             "bootflash:/ivr/prompts/noExist.au"
set prompt(toOperator)          "bootflash:/ivr/prompts/toSecretary.au"
set prompt(noAnswer)            "bootflash:/ivr/prompts/noAnswer.au"
set prompt(toGlobalCC)          "bootflash:/ivr/prompts/toGlobalCC.au"
set prompt(malfunction)         "bootflash:/ivr/prompts/mailfunction.au"
set prompt(signal)              "bootflash:/ivr/prompts/signal.au"
}

# =============================================================================
# 2. PROCEDURE FOR CALCULATING WORKING TIME UTC+3 (SCHEDULE: 08:00 – 20:00)
# =============================================================================
proc getDate { } {
    global numbers; global workingTime

    puts "\n\n IVR - \[$numbers(companyName)\] Calculating the working time (General schedule: 08:00 - 20:00)\n\n"

    set current_seconds [clock seconds]
    set msk_seconds [expr {$current_seconds + 10800}] 

    set hourIs [scan [clock format $msk_seconds -format %H -gmt true] %d]
    set minIs  [scan [clock format $msk_seconds -format %M -gmt true] %d]
    set dayIs  [clock format $msk_seconds -format %A -gmt true]
    set dateIs [clock format $msk_seconds -format %d.%m -gmt true]

    set current_total_minutes [expr {($hourIs * 60) + $minIs}]

    # The company’s working hours are from 08:00 (480 minutes) to 20:00 (1200 minutes).
    set work_start_minutes [expr {8 * 60}]    
    set work_end_minutes   [expr {20 * 60}]   

    puts "\n\n IVR - \[$numbers(companyName)\] Calendar check: $hourIs:$minIs ($current_total_minutes min), dayIs=$dayIs, date=$dateIs\n\n"

    set holidays {
        01.01 02.01 03.01 04.01 05.01 06.01 07.01 08.01 09.01 10.01 
        21.02 22.02 23.02 06.03 07.03 08.03 01.05 02.05 03.05 08.05 
        09.05 10.05 12.06 13.06 14.06 04.11 31.12    
    }

    set workingTime 1

    if {$dayIs == "Sunday" || $dayIs == "Saturday"} {
        set workingTime 0
    }
    if {$current_total_minutes < $work_start_minutes || $current_total_minutes >= $work_end_minutes} {
        set workingTime 0
    }
    if {[lsearch $holidays $dateIs] != -1} {
        set workingTime 0
    }

    if {$workingTime} {
        puts "\n\n IVR - \[$numbers(companyName)\] Result: Current time is WORKING\n\n"
    } else {
        puts "\n\n IVR - \[$numbers(companyName)\] Result: Current time is NOT WORKING.\n\n"
    }
}


# =============================================================================
# 3. CALL START PROCEDURE (ACCESS TO THE MENU IS AVAILABLE 24/7)
# =============================================================================
proc PlayWelcome { } {
    global prompt; global param; global numbers

    setCallVars
    
    puts "\n\n IVR - \[$numbers(companyName)\] Call start procedure (playWelcome) — 24/7\n\n"

    # We calculate the working time (the workingTime flag is now used only inside the buttons and the timeout).
    getDate

    set param(interruptPrompt)      true  
    set param(abortKey)             *     
    set param(dialPlan)             false 
    set param(enableReporting)      true  
    set param(initialDigitTimeout)  10
    set param(interDigitTimeout)    5
    set param(maxDigits)            $numbers(lenToFix)
    set param(minDigits)            1

    leg setupack leg_incoming; leg proceeding leg_incoming; leg connect leg_incoming 

    puts "\n\n IVR - \[$numbers(companyName)\] We switch the FSM to TRYING and enable the sequential playback of three files\n\n"
    
    # We forcibly switch the FSM to the working mode of waiting for digits.
    fsm setstate TRYING
    leg collectdigits leg_incoming param
    
    # We start the greeting files, instructions, and menu.
    media play leg_incoming $prompt(welcome) $prompt(takeNumber) $prompt(menu)
}

# =============================================================================
# 4. ROOM SETUP / WAITING PROCEDURE WITH MOH MUSIC
# =============================================================================
proc playTakeNumber { } {
    global prompt; global numbers; global param

    puts "\n\n IVR - \[$numbers(companyName)\] Performing the wait/repeat number procedure (playTakeNumber)\n\n"

    catch { timer stop t1 }
    set numbers(userBuffer) "" 
    
    # We guarantee that the АЫЬ is in working order.
    fsm setstate TRYING

    if {$numbers(currentTry) <= $numbers(maxTry)} {
        set param(enableReporting)      true
        set param(initialDigitTimeout)  10
        set param(interDigitTimeout)    5
        set param(maxDigits)            $numbers(lenToFix)
        set param(minDigits)            1

        leg collectdigits leg_incoming param
        
        if {$numbers(currentTry) == 0} {
            media play leg_incoming $prompt(onHold)
        } else {
            media play leg_incoming $prompt(takeNumber) $prompt(onHold)
        }
        
        catch { timer start named_timer $numbers(waitingTime) t1 }
    } else { 
        GoToOperator
    }
}


# =============================================================================
# 5. TRANSFER BY TIMEOUT (HANDLING BY THE COMPANY’S OPERATOR)
# =============================================================================
proc GoToOperator { } {
    global numbers; global prompt
    puts "\n\n IVR - \[$numbers(companyName)\] Carrying out the care procedure for the Operator (GoToOperator)\n\n"
    catch { timer stop t1 }
    media stop leg_incoming
    fsm setstate CALLOPERATOR
    if {[info exists prompt(toOperator)]} {
        media play leg_incoming $prompt(toOperator)
    }
}

proc ConnectToLocalOperator { } {
    global numbers; global workingTime; global prompt
    
    if {$workingTime} {
        # DURING THE DAY: Transfer the call to the company’s daytime operator (secretary) with the prefix.
        fsm setstate CALLCONNECTED
        set final_operator "$numbers(prefix)$numbers(operator)"
        puts "\n\n IVR - \[$numbers(companyName)\] Timeout transfer to the operator’s day‑time account: $final_operator\n\n"
        set numbers(lastAttemptedDest) $final_operator
        leg setup $final_operator callInfo leg_incoming
    } else {
        # AT NIGHT: Since the operator is an ordinary employee, we hang up with a standard nighttime hang‑up
        puts "\n\n IVR - \[$numbers(companyName)\] Timeout during NON‑WORKING HOURS. Operator unavailable. Call ended\n\n"
        fsm setstate CALLDISCONNECTED
        media play leg_incoming $prompt(noWorkingTime) $prompt(goodbye)
    }
}


# =============================================================================
# 6. UNIVERSAL SYMBOL‑BY‑SYMBOL VALIDATION AND DISTRIBUTION OF MENU BUTTONS
# =============================================================================

# 6.0 MICROFUNCTION FOR CHECKING THE START OF AN EMPLOYEE’S NUMBER
# Returns: 1 — if the pressed digit is the start for pattern(X) CLI, 0 — if not
proc IsEmployeeStart { first_digit } {
    global numbers
    
    foreach cisco_pattern $numbers(savedPatternsList) {
        # We get the very first character of the mask (for example, “6” from “660.”)
        set pattern_start [string index $cisco_pattern 0]
        
        # If a range is used in the mask (for example, “6[5-8]9.”), we check it using a regular expression
        if {$pattern_start == "\["} {
            # We select the entire range up to the closing bracket.
            set close_pos [string first "\]" $cisco_pattern]
            set range_re "^[string range $cisco_pattern 0 $close_pos]"
            if {[regexp $range_re $first_digit]} { return 1 }
        } else {
            # Direct comparison for ordinary numbers (not patterns)
            if {$pattern_start == $first_digit} { return 1 }
        }
    }
    return 0
}

# 6.1 Automatic isolation: checks whether the first digit of the buffer matches the beginning of the patterns
proc IsEmployeePrefix { current_buffer } {
    global numbers
    
    # We get the very first digit pressed in the current call
    set first_char [string index $current_buffer 0]
    
    # We will use IsEmployeeStart function to check whether this number is reserved for employees
    if {[IsEmployeeStart $first_char]} {
        return 1 ;# This is the employee prefix according to the CLI pattern
    }
    return 0 ;# Free digit, can be used in the menu (no digit, true/false)
}

# 6.2 CLI patterns verification logical block
proc ValidateCliPatterns { current_buffer current_len } {
    global numbers
    foreach cisco_pattern $numbers(savedPatternsList) {
        regsub -all {\.} $cisco_pattern {\d} tcl_pattern
        set regex_parts ""
        set i 0
        set current_pos 0
        while {$i < $current_len && $current_pos < [string length $tcl_pattern]} {
            if {[string index $tcl_pattern $current_pos] == "\["} {
                set close_pos [string first "\]" $tcl_pattern $current_pos]
                if {$close_pos == -1} { break }
                append regex_parts [string range $tcl_pattern $current_pos $close_pos]
                set current_pos [expr {$close_pos + 1}]
            } else {
                if {[string range $tcl_pattern $current_pos [expr {$current_pos + 2}]] == "\\d"} {
                    append regex_parts "\\d"
                    set current_pos [expr {$current_pos + 2}]
                } else {
                    append regex_parts [string index $tcl_pattern $current_pos]
                    incr current_pos
                }
            }
            incr i
        }
        set final_re "^$regex_parts"
        if {[regexp $final_re $current_buffer]} {
            return 1
        }
    }
    return 0
}

# =============================================================================
# 6.3 The matrix of direction distribution based on the accumulated menu buffer
# =============================================================================
proc HandleMenuRouting { current_buffer } {
    global workingTime; global numbers; global prompt

    set raw_target ""

    switch $current_buffer {
        "2" {
            set raw_target [expr {$workingTime ? "1022835" : "1022835"}]
        }
        "3" {
            # Regular employees: during the day, at 1112; at night, we issue marker “1” (noWorkingTime)
            set raw_target [expr {$workingTime ? "1112" : "1"}]
        }
        "4" {
            # Duty service: during the day, at 1210; at night, issue marker “2” (noWorkingTime0820).
            set raw_target [expr {$workingTime ? "1210" : "2"}]
        }
        "5" {
            set raw_target [expr {$workingTime ? "1611" : "2"}]
        }
        "6" {
            set raw_target [expr {$workingTime ? "1022835" : "1022835"}]
        }
        "7" {
            # Regular employees: marker “1” at night
            set raw_target [expr {$workingTime ? "1313" : "2"}]
        }
        "8" {
            # Duty service: at night, marker “2”
            set raw_target [expr {$workingTime ? "1258" : "2"}]
        }
        "9" {
            # Duty service: at night, marker “2”
            set raw_target [expr {$workingTime ? "1022835" : "2"}]
        }
        "0" {
            set raw_target [expr {$workingTime ? "1111" : "1"}]
        }
        default {
            puts "\n\n IVR - \[$numbers(companyName)\] The wrong menu button was pressed. '$current_buffer'\n\n"
            catch { timer stop t1 }; incr numbers(currentTry)
            media play leg_incoming $prompt(noExist)
            fsm setstate TRYAGAIN
            return 0
        }
    }

    # --- STAGE 3: Finalization and call ---
    catch { timer stop t1 }
    
    # SCENARIO A: Regular employees (marker “1” or empty value)
    if {$raw_target == "" || $raw_target == "1"} {
        puts "\n\n IVR - \[$numbers(companyName)\] Button $current_buffer: Regular employees are not working. Hang up\n\n"
        fsm setstate CALLDISCONNECTED
        media play leg_incoming $prompt(noWorkingTime) $prompt(goodbye)
        return 0
    }

    # СЦЕНАРИЙ Б: Исключение — Дежурная служба (маркер "2")
    if {$raw_target == "2"} {
        puts "\n\n IVR - \[$numbers(companyName)\] Button $current_buffer: The duty service is not working. Hang up \[08-20\].\n\n"
        fsm setstate CALLDISCONNECTED
        media play leg_incoming $prompt(noWorkingTime0820) $prompt(goodbye)
        return 0
    }

    # Automatic prefix control based on number length
    set target_length [string length $raw_target]
    if {$target_length == $numbers(lenToFix)} {
        set final_target "$numbers(prefix)$raw_target"
    } else {
        set final_target $raw_target
    }

    puts "\n\n IVR - \[$numbers(companyName)\] Menu routing $current_buffer -> $final_target\n\n"
    fsm setstate CALLCONNECTED
    set numbers(lastAttemptedDest) $final_target
    CheckCallersAndConnect $final_target
    return 0
}

# 6.4 Input dispatcher (called by the gateway for each character pressed)
proc CheckDigitByDigit { } {
    global numbers; global prompt

    set current_digit [infotag get evt_digit]
    if {$current_digit == "T"} { return } 

    append numbers(userBuffer) $current_digit
    set current_buffer $numbers(userBuffer)
    set current_len [string length $current_buffer]

    puts "\n\n IVR - \[$numbers(companyName)\] Pressed: $current_digit | Current buffer: '$current_buffer' (Length: $current_len)\n\n"

    if {$current_len == 1} {
        media stop leg_incoming
    }

    # PREFIX CHECK: We rely strictly on the numbers list (savedPatternsList) via IsEmployeePrefix
    if {[IsEmployeePrefix $current_buffer]} {
        
        if {$current_len == $numbers(lenToFix)} {
            if {[ValidateCliPatterns $current_buffer $current_len]} {
                puts "\n\n IVR - \[$numbers(companyName)\] SUCCESS: Employee number '$current_buffer' corresponds to patterns\n\n"
                catch { timer stop t1 }
                
                global workingTime
                if {$workingTime == 0} {
                    puts "\n\n IVR - \[$numbers(companyName)\] Attempt to call an employee ($current_buffer) outside of working hours. Blocking\n\n"
                    fsm setstate CALLDISCONNECTED
                    media play leg_incoming $prompt(noWorkingTime) $prompt(goodbye)
                    return
                }

                set final_destination "$numbers(prefix)$current_buffer"
                fsm setstate CALLCONNECTED
                set numbers(lastAttemptedDest) $final_destination
                CheckCallersAndConnect $final_destination
                return
            } else {
                puts "\n\n IVR - \[$numbers(companyName)\] ERROR: The number dialed '$current_buffer' does not conform to the pattern!\n\n"
                catch { timer stop t1 }; incr numbers(currentTry) 
                media play leg_incoming $prompt(noExist) 
                fsm setstate TRYAGAIN
                return
            }
        }
        return
    }

    # --- ROUTING MENU (Only buttons 0, 2-9 are included here) ---
    set menu_result [HandleMenuRouting $current_buffer]
    if {$menu_result == 0 || $menu_result == 1} {
        return
    }
}

# =============================================================================
# 7. PROCEDURE FOR INITIATING NETWORK TRANSIT AND REPLACING AON
# =============================================================================
proc CheckCallersAndConnect {digit} {
    global numbers
    set callernumber [infotag get leg_ani]
    switch $callernumber {
        "9120000000" {set callInfo(displayInfo) "Director(mobile)"}
        "9130000000" {set callInfo(displayInfo) "Buhgalter(mobile)"}
        default {}
    }
    leg setup $digit callInfo leg_incoming
}

# =============================================================================
# 8. PROCEDURE FOR MONITORING THE RESPONSE AND NETWORK FAILURES OF THE LINE
# =============================================================================

# 8.1 Signal status analysis point
proc CallIsConnect { } {
    global prompt; global numbers

    catch { timer stop t1 }
    set status [infotag get evt_status]
    
    if {[info exists numbers(lastAttemptedDest)]} {
        set attempted_dn $numbers(lastAttemptedDest)
        } else {
            set attempted_dn "UNKNOWN_DEST"
        }
        
        set operator_with_prefix "$numbers(prefix)$numbers(operator)"
        puts "\n\n IVR - \[$numbers(companyName)\] Line response status: $status | Direction: '$attempted_dn'\n\n"

    # Scenario 1: Successful response (The called party picked up the phone)
    if {$status == "ls_000"} {
        puts "\n\n IVR - \[$numbers(companyName)\] SUCCESS: Connection established\n\n"
        fsm setstate CALLACTIVE
        return
    }

    # Scenario 2: Handling signal failures and unavailability
    media stop leg_incoming

    if {$attempted_dn != $operator_with_prefix && $attempted_dn != $numbers(globalCC)} {
        HandleEmployeeCallFailure $status
        } else {
            HandleOperatorCallFailure $attempted_dn $operator_with_prefix
        }
    }

# 8.2 A failure occurred when trying to reach a regular employee.
proc HandleEmployeeCallFailure { status } {
    global numbers; global prompt
    incr numbers(currentTry)
    puts "\n\n IVR - \[$numbers(companyName)\] The employee is unavailable. Attempt $numbers(currentTry) from $numbers(maxTry)\n\n"
    
    if {$numbers(currentTry) <= $numbers(maxTry)} {
        if {$status == "ls_020"} {
            media play leg_incoming $prompt(noExist)
        } else {
            media play leg_incoming $prompt(noAnswer)
        }
        fsm setstate TRYAGAIN
    } else {
        puts "\n\n IVR - \[$numbers(companyName)\] The attempt limit has been exhausted. Switching to the operator\n\n"
        GoToOperator
    }
}


# 8.3 Critical failure when trying to reach the company’s operator.
proc HandleOperatorCallFailure { attempted_dn operator_with_prefix } {
    global numbers; global prompt
    
    if {$attempted_dn == $operator_with_prefix && $numbers(go2GCC) == "1"} {
        puts "\n\n IVR - \[$numbers(companyName)\] The local operator is busy. We are transferring the call to the Global Call Center\n\n"
        media play leg_incoming $prompt(toGlobalCC)
        set numbers(lastAttemptedDest) $numbers(globalCC)
        fsm setstate CALLCONNECTED
        leg setup $numbers(globalCC) callInfo leg_incoming
    } else {
        puts "\n\n IVR - \[$numbers(companyName)\] CRITICAL EMERGENCY: Backup routes are unavailable. Cancel\n\n"
        fsm setstate CALLDISCONNECTED
        media play leg_incoming $prompt(malfunction) $prompt(signal)
    }
}

# =============================================================================
# 9. CALL TERMINATION PROCEDURE
# =============================================================================
proc AbortCall { } {
    global numbers
    puts "\n\n IVR - \[$numbers(companyName)\] Call termination procedure (AbortCall)\n\n"
    call close 
}

proc DoNothing { } { }

# =============================================================================
#  FSM TRANSITION MAP
# =============================================================================

# Forced drop in case of loss of connection at any stage.
set ivr_fsm(any_state,ev_disconnected)              "AbortCall,          same_state"

# Entering the script: we initialize the variables, the working time
set ivr_fsm(CALLCOMES,ev_setup_indication)          "PlayWelcome,        same_state"

# The system will arrive here when  prompts have finished playing out completely (we turn on the music and the timer)
set ivr_fsm(CALLCOMES,ev_media_done)                "playTakeNumber,     TRYING"

# We catch the end of the prompts within the TRYING state
set ivr_fsm(TRYING,ev_media_done)                    "playTakeNumber,     same_state"

# Processing of each key pressed in the main operating mode
set ivr_fsm(TRYING,ev_digit_end)                     "CheckDigitByDigit,  same_state"

# Activation of the timeout timer (20 seconds -> transfer to the secretary)
set ivr_fsm(TRYING,ev_named_timer)                   "GoToOperator,       same_state"

# Cisco technical event indicating the end of collection (simply ignore)
set ivr_fsm(TRYING,ev_collectdigits_done)            "DoNothing,          same_state"

# Returning to the operational mode after playing the error message
set ivr_fsm(TRYAGAIN,ev_media_done)                 "playTakeNumber,     TRYING"

# The operator’s line is ready for connection
set ivr_fsm(CALLOPERATOR,ev_media_done)             "ConnectToLocalOperator, same_state"

# Checking the response status of the called employee/operator
set ivr_fsm(CALLCONNECTED,ev_setup_done)            "CallIsConnect,      same_state"

# The call is over, the called party has hung up.
set ivr_fsm(CALLACTIVE,ev_disconnected)             "AbortCall,          CALLDISCONNECTED"

# Termination of the session after playing the goodbye prompts (“Goodbye”)
set ivr_fsm(CALLDISCONNECTED,ev_media_done)        "AbortCall,          same_state"
set ivr_fsm(CALLDISCONNECTED,ev_disconnected)      "AbortCall,          same_state"
set ivr_fsm(CALLDISCONNECTED,ev_disconnect_done)   "AbortCall,          same_state"

# Entry point for initializing the FSM
fsm define ivr_fsm CALLCOMES
