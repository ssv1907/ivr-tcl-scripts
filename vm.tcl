# =============================================================================
# OPTIMIZED BASE TCL IVR SCRIPT
# Author: Sergey Sergeev @2026
# License: Apache License, Version 2.0
# version 3
# =============================================================================

proc init { } {
# System initialization of the Cisco IOS service. We leave it empty.
}

# =============================================================================
# 1. PROCEDURE FOR SETTING COMMON VARIABLES AND AUDIO CONSTANTS
# =============================================================================
proc setCallVars { } {
    global prompt; global numbers; global param

    set numbers(companyName)  [param read name]      

    puts "\n\n IVR - \[$numbers(companyName)\] Initialization of the call passport.\n\n"

    set numbers(operator)     [param read operdn]    
    set numbers(prefix)       [param read prefix]    
    set numbers(lenToFix)     [param read length]    
    set numbers(go2GCC)       [param read go2GCC]    

    set numbers(userBuffer) ""       
    set numbers(keyForOperator) 5    
    set numbers(waitingTime)    20   
    set numbers(maxTry)         2    
    set numbers(currentTry)     0    
    set numbers(globalCC) "09055555" 

# Safe collection of numbered patterns from CLI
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

set prompt(welcome)       [param read welcome]   
set prompt(goodbye)       "bootflash:/ivr/prompts/goodbye.au"
set prompt(noWorkingTime) "bootflash:/ivr/prompts/noWorkingTime.au"
set prompt(takeNumber)    "bootflash:/ivr/prompts/takeNumber.au"
set prompt(onHold)        "bootflash:/ivr/prompts/music-on-hold.au"
set prompt(busy)          "bootflash:/ivr/prompts/busy.au"
set prompt(noExist)       "bootflash:/ivr/prompts/noExist.au"
set prompt(toOperator)    "bootflash:/ivr/prompts/toOperator.au"
set prompt(noAnswer)      "bootflash:/ivr/prompts/noAnswer.au"
set prompt(toGlobalCC)    "bootflash:/ivr/prompts/toGlobalCC.au"
set prompt(malfunction)   "bootflash:/ivr/prompts/mailfunction.au"
set prompt(signal)        "bootflash:/ivr/prompts/signal.au"
}

# =============================================================================
# 2. PROCEDURE FOR CALCULATING WORKING TIME UTC+3 (INCLUDING HOLIDAYS)
# =============================================================================
proc getDate { } {
    global numbers; global workingTime

    puts "\n\n IVR - \[$numbers(companyName)\] We calculate working time.\n\n"

    set current_seconds [clock seconds]
    set msk_seconds [expr {$current_seconds + 10800}] 

    set hourIs [scan [clock format $msk_seconds -format %H -gmt true] %d]
    set dayIs  [clock format $msk_seconds -format %A -gmt true]
    set dateIs [clock format $msk_seconds -format %d.%m -gmt true]

    puts "\n\n IVR - \[$numbers(companyName)\] Checking the calendar: hour=$hourIs, day=$dayIs, date=$dateIs\n\n"

    set holidays {
        01.01 02.01 03.01 04.01 05.01 06.01 07.01 08.01 
        23.02 08.03 01.05 09.05 12.06 04.11
    }

    set workingTime 1

    if {$dayIs == "Sunday" || $dayIs == "Saturday"} {
        set workingTime 0
    }
    if {$hourIs >= 18 || $hourIs < 8} {
        set workingTime 0
    }
    if {[lsearch $holidays $dateIs] != -1} {
        set workingTime 0
    }
}

# =============================================================================
# 3. CALL START PROCEDURE 
# =============================================================================
proc PlayWelcome { } {
    global prompt; global param; global numbers; global workingTime

    setCallVars

    puts "\n\n IVR - \[$numbers(companyName)\] Call initiation procedure (playWelcome)\n\n"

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

    if {$workingTime} {
        puts "\n\n IVR - \[$numbers(companyName)\] WORKING — We’re enabling button press tracking and the greeting.\n\n"
        leg collectdigits leg_incoming param
        media play leg_incoming $prompt(welcome)
        } else {
        puts "\n\n IVR - \[$numbers(companyName)\] NOT WORKING — we’re putting the FSM into nighttime shutdown mode.\n\n"
            fsm setstate CALLDISCONNECTED
            media play leg_incoming $prompt(welcome) $prompt(noWorkingTime) $prompt(goodbye)
        }
    }

# =============================================================================
# 4. REDUAL PROCEDURE IN CASE OF AN INPUT ERROR WITH MOH MUSIC
# =============================================================================
proc playTakeNumber { } {
    global prompt; global numbers; global param

    puts "\n\n IVR - \[$numbers(companyName)\] Performing the number redial procedure (playTakeNumber)\n\n"

    catch { timer stop t1 }
    set numbers(userBuffer) "" 

    if {$numbers(currentTry) <= $numbers(maxTry)} {
        set param(enableReporting)      true
        set param(initialDigitTimeout)  10
        set param(interDigitTimeout)    5
        set param(maxDigits)            $numbers(lenToFix)
        set param(minDigits)            1

        leg collectdigits leg_incoming param

media play leg_incoming $prompt(takeNumber) -background $prompt(onHold)
catch { timer start named_timer $numbers(waitingTime) t1 }
} else { 
    GoToOperator
}
}

# =============================================================================
# 5. PROCEDURE TRANSFER BY TIMEOUT (HANDLING BY THE COMPANY’S OPERATOR)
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
    global numbers
    fsm setstate CALLCONNECTED
    set final_operator "$numbers(prefix)$numbers(operator)"
    set numbers(lastAttemptedDest) $final_operator
    leg setup $final_operator callInfo leg_incoming
}

proc AbortCall { } { 
    global numbers
    puts "\n\n IVR - \[$numbers(companyName)\] Call termination procedure (AbortCall)\n\n"
    call close 
}

proc DoNothing { } { }

# =============================================================================
# 6. PROCEDURE UNIVERSAL SYMBOL‑BY‑SYMBOL VALIDATION
# =============================================================================

# 6.1 The CLI mask verification logic block (returns 1 or 0)
proc ValidateCliPatterns { current_buffer current_len } {
    global numbers

    foreach cisco_pattern $numbers(savedPatternsList) {
        # We break down the Cisco mask into individual elements (a character, a dot, or a range [...])
        set tokens [regexp -all -inline {\[[^\]]+\]|.} $cisco_pattern]
        
        if {$current_len > [llength $tokens]} {
            continue
        }

        # We take exactly as many mask elements as there are digits already entered.
        set sub_tokens [lrange $tokens 0 [expr {$current_len - 1}]]
        
        # We are assembling a correct regular expression.
        set final_re "^"
        foreach tok $sub_tokens {
            if {$tok == "."} {
                append final_re {[0-9]}
            } else {
                append final_re $tok
            }
        }

        if {[regexp $final_re $current_buffer]} {
            return 1
        }
    }
    return 0
}


# 6.2 Input dispatcher (called by the gateway for each character pressed)
proc CheckDigitByDigit { } {
    global numbers; global prompt

    set current_digit [infotag get evt_digit]
    if {$current_digit == "T"} { return } 

    append numbers(userBuffer) $current_digit
    set current_buffer $numbers(userBuffer)
    set current_len [string length $current_buffer]

    puts "\n\n IVR - \[$numbers(companyName)\] The key has been pressed: $current_digit | Current buffer: '$current_buffer' (Length: $current_len)\n\n"

    if {$current_len == 1} {
        media stop leg_incoming
    }

    # INSTANT POINT CALL TO CLI VALIDATION MICROFUNCTION
    if {![ValidateCliPatterns $current_buffer $current_len]} {
        puts "\n\n IVR - \[$numbers(companyName)\] ERROR: Buffer '$current_buffer' disrupts the available patterns!\n\n"
        catch { timer stop t1 }
        incr numbers(currentTry) 
        media play leg_incoming $prompt(noExist) 
        fsm setstate TRYAGAIN
        return
    }

    # SUCCESS MARGIN: All digits of the internal number are collected without errors!
    if {$current_len == $numbers(lenToFix)} {
        puts "\n\n IVR - \[$numbers(companyName)\] SUCCESS: Number '$current_buffer' completely matched one of the pattern.\n\n"
        catch { timer stop t1 }
        
        set final_destination "$numbers(prefix)$current_buffer"
        fsm setstate CALLCONNECTED
        set numbers(lastAttemptedDest) $final_destination
        CheckCallersAndConnect $final_destination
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

    # Scenario 1: Successful response (The subscriber picked up the phone)
    if {$status == "ls_000"} {
        puts "\n\n IVR - \[$numbers(companyName)\] SUCCESS: Connection established.\n\n"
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
                puts "\n\n IVR - \[$numbers(companyName)\] The attempt limit has been exhausted. Switching to the operator.\n\n"
                GoToOperator
            }
        }

# 8.3 Critical failure when trying to reach the company’s operator.
proc HandleOperatorCallFailure { attempted_dn operator_with_prefix } {
    global numbers; global prompt
    
    if {$attempted_dn == $operator_with_prefix && $numbers(go2GCC) == "1"} {
        puts "\n\n IVR - \[$numbers(companyName)\] The local operator is busy, redirect to the Global Call Center.\n\n"
        media play leg_incoming $prompt(toGlobalCC)
        set numbers(lastAttemptedDest) $numbers(globalCC)
        fsm setstate CALLCONNECTED
        leg setup $numbers(globalCC) callInfo leg_incoming
        } else {
            puts "\n\n IVR - \[$numbers(companyName)\] CRITICAL EMERGENCY: Backup routes are unavailable.\n\n"
            fsm setstate CALLDISCONNECTED
            media play leg_incoming $prompt(malfunction) $prompt(signal)
        }
    }

# =============================================================================
# FSM TRANSITION MAP
# =============================================================================

set ivr_fsm(any_state,ev_disconnected)              "AbortCall,          same_state"
set ivr_fsm(CALLCOMES,ev_setup_indication)          "PlayWelcome,        same_state"
set ivr_fsm(CALLCOMES,ev_media_done)                "playTakeNumber,     TRYING"
set ivr_fsm(TRYING,ev_digit_end)                     "CheckDigitByDigit,  same_state"
set ivr_fsm(TRYING,ev_named_timer)                   "GoToOperator,       same_state"
set ivr_fsm(TRYING,ev_collectdigits_done)            "DoNothing,          same_state"
set ivr_fsm(TRYAGAIN,ev_media_done)                 "playTakeNumber,     TRYING"
set ivr_fsm(CALLOPERATOR,ev_media_done)             "ConnectToLocalOperator, same_state"
set ivr_fsm(CALLCONNECTED,ev_setup_done)            "CallIsConnect,      same_state"
set ivr_fsm(CALLACTIVE,ev_disconnected)             "AbortCall,          CALLDISCONNECTED"
set ivr_fsm(CALLDISCONNECTED,ev_media_done)        "AbortCall,          same_state"
set ivr_fsm(CALLDISCONNECTED,ev_disconnected)      "AbortCall,          same_state"
set ivr_fsm(CALLDISCONNECTED,ev_disconnect_done)   "AbortCall,          same_state"
fsm define ivr_fsm CALLCOMES
