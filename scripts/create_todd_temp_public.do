version 18.5
capture log close
clear all
set more off
set varabbrev off

/*
Create the public temporary files expected by the Hendricks-Schoellman
replication code in Data/Todd/temp.

This is the public Step 1 preprocessing from nis_other_pwt71.do, adapted so
the script can live outside the data folder while the data remain in Dropbox,
and kept separate from the restricted NIS steps.
*/

local sectoraccounting "/Users/akos/Library/CloudStorage/Dropbox/AkosBertRichard/SectorAccounting"
capture confirm file "`sectoraccounting'/Data/Todd/nis_other_pwt71.do"
if _rc {
	local sectoraccounting "/Users/akos/Dropbox/AkosBertRichard/SectorAccounting"
}
local todd "`sectoraccounting'/Data/Todd"
capture confirm file "`todd'/nis_other_pwt71.do"
if _rc {
	di as error "Could not locate Data/Todd."
	exit 601
}

cd "`todd'"
capture mkdir "./temp"

*******************************************************************************
* 1.1 Crosswalks
*******************************************************************************

import delimited using "./raw data/crosswalk/iso_bpld.csv", varnames(1) clear
save ./temp/iso_bpld.dta, replace

import delimited "./raw data/crosswalk/iso oldnew.csv", varnames(1) clear
save ./temp/iso_oldnew.dta, replace

import delimited "./raw data/crosswalk/country_iso.csv", varnames(nonames) clear
rename v1 code
rename v2 name
rename v3 iso
save ./temp/country_iso.dta, replace

*******************************************************************************
* 1.2 PWT average income data
*******************************************************************************

import delimited "./raw data/pwt/pwt_71.csv", clear
destring rgdpwok xrat ppp, replace ignore("na")
rename countryisocode iso
drop if iso == "CHN"
merge m:1 iso using ./temp/iso_oldnew.dta
replace iso = iso_replace if !missing(iso_replace)
drop _merge iso_replace

gen rgdpwok2 = rgdpwok if iso == "USA"
egen rgdpwokusa = max(rgdpwok2), by(year)
gen gdp = rgdpwokusa / rgdpwok

gen gdp3 = gdp if year == 2005
replace gdp3 = gdp if year == 1996 & iso == "BMU"
replace gdp3 = gdp if year == 2000 & inlist(iso, "DMA", "GRD", "SYC")
egen gdp2005 = max(gdp3), by(iso)

keep iso year gdp gdp2005 rgdpwok
rename year incwage_refyear
rename rgdpwok gdp_unnorm

preserve
	keep iso incwage_refyear gdp gdp_unnorm
	save ./temp/gdp.dta, replace
restore

keep if incwage_refyear == 2005
keep gdp2005 iso
save ./temp/gdp2005.dta, replace

import excel "./raw data/pwt/pwt_56.xls", sheet("PWT56") firstrow clear
rename RGDPW rgdpwok
rename Year year

keep if Country == "U.S.S.R." | Country == "YUGOSLAVIA" | Country == "CZECHOSLOVAKIA" | Country == "MYANMAR" | Country == "U.S.A."
gen iso = "SUN" if Country == "U.S.S.R."
replace iso = "YUG" if Country == "YUGOSLAVIA"
replace iso = "CSK" if Country == "CZECHOSLOVAKIA"
replace iso = "MMR" if Country == "MYANMAR"
replace iso = "USA" if Country == "U.S.A."

keep iso rgdpwok year
gen rgdpwok2 = rgdpwok if iso == "USA"
egen rgdpwokusa = max(rgdpwok2), by(year)
gen gdp = rgdpwokusa / rgdpwok

gen gdp2 = gdp if year == 1990 & (iso == "YUG" | iso == "CSK")
replace gdp2 = gdp if year == 1989 & (iso == "MMR" | iso == "SUN")
egen gdp2005 = max(gdp2), by(iso)

rename year incwage_refyear
rename rgdpwok gdp_unnorm
drop if iso == "USA"

preserve
	keep iso incwage_refyear gdp gdp_unnorm
	append using ./temp/gdp.dta
	save ./temp/gdp.dta, replace
restore

keep if inlist(iso, "YUG", "CSK", "MMR", "SUN")
keep gdp2005 iso
append using ./temp/gdp2005.dta
duplicates drop iso, force
save ./temp/gdp2005.dta, replace

*******************************************************************************
* 1.3 Currency and inflation auxiliaries
*******************************************************************************

import delimited "./raw data/crosswalk/iso_currency_match.csv", clear
replace iso = trim(iso)
save ./temp/isocurrency.dta, replace

import delimited "./raw data/wdi/wdi_inflation.csv", clear
drop in 1/2
rename v1 country
rename v2 iso
drop v3 v4

forvalues x = 5/60 {
	local y = `x' + 1955
	rename v`x' inflation`y'
}

reshape long inflation, i(country iso) j(incwage_refyear)
gen flag_inflation = 1 if inflation > 50 & !missing(inflation)
replace flag_inflation = 0 if inflation <= 50
egen flag_inflationever = max(flag_inflation), by(iso)
keep iso incwage_refyear flag_inflation*
save ./temp/wdi_inflation.dta, replace

import delimited "./raw data/crosswalk/devaluation.csv", varnames(1) clear
replace flag_devaluation = 0 if missing(flag_devaluation)
drop if missing(currency)
save ./temp/devaluation.dta, replace

*******************************************************************************
* 1.4 PWT conversion factors
*******************************************************************************

import delimited "./raw data/pwt/pwt_71.csv", clear
rename countryisocode iso
drop if iso == "CHN"
merge m:1 iso using ./temp/iso_oldnew.dta
replace iso = iso_replace if !missing(iso_replace)
drop _merge iso_replace
destring xrat ppp, replace ignore("na")
gen cola = ppp / xrat
keep iso year cola
rename year incwage_refyear
save ./temp/cola.dta, replace

import delimited "./raw data/pwt/pwt_71.csv", clear
rename currency_unit currency_name
replace currency_name = "CFA Franc" if currency_name == "CFA Franc BEAC"
destring xrat, replace ignore("na")
merge m:1 currency_name using ./temp/devaluation.dta
keep currency year xrat
drop if missing(currency) | currency < 0
duplicates drop currency year, force
rename year incwage_refyear
save ./temp/xrate.dta, replace

import delimited "./raw data/pwt/pwt_62.csv", clear
rename countryisocode iso
destring xrat, replace ignore("na")

gen currency = .
keep if iso == "AUT" | iso == "BEL" | iso == "CYP" | iso == "GER" | iso == "ESP" | ///
	iso == "FIN" | iso == "FRA" | iso == "GRC" | iso == "IRL" | iso == "ITA" | ///
	iso == "LUX" | iso == "NLD" | iso == "PRT" | iso == "SVK" | iso == "ZWE" | ///
	iso == "SLV" | iso == "MLT"
replace currency = 4 if iso == "AUT"
replace xrat = xrat * 13.7603 if year >= 1999 & iso == "AUT"
replace currency = 5 if iso == "BEL"
replace xrat = xrat * 40.3388 if year >= 1999 & iso == "BEL"
replace currency = 15 if iso == "CYP"
replace currency = 23 if iso == "GER"
replace xrat = xrat * 1.95583 if year >= 1999 & iso == "GER"
replace currency = 54 if iso == "ESP"
replace xrat = xrat * 166.386 if year >= 1999 & iso == "ESP"
replace currency = 21 if iso == "FIN"
replace xrat = xrat * 5.94573 if year >= 1999 & iso == "FIN"
replace currency = 22 if iso == "FRA"
replace xrat = xrat * 6.55957 if year >= 1999 & iso == "FRA"
replace currency = 25 if iso == "GRC"
replace xrat = xrat * 340.75 if year >= 2001 & iso == "GRC"
replace currency = 32 if iso == "IRL"
replace xrat = xrat * 0.787564 if year >= 1999 & iso == "IRL"
replace currency = 33 if iso == "ITA"
replace xrat = xrat * 1936.27 if year >= 1999 & iso == "ITA"
replace currency = 39 if iso == "LUX"
replace xrat = xrat * 40.3399 if year >= 1999 & iso == "LUX"
replace currency = 18 if iso == "NLD"
replace xrat = xrat * 2.20371 if year >= 1999 & iso == "NLD"
replace currency = 48 if iso == "PRT"
replace xrat = xrat * 200.482 if year >= 1999 & iso == "PRT"
replace currency = 143 if iso == "SVK"
replace currency = 64 if iso == "ZWE"
replace currency = 86 if iso == "SLV"
replace currency = 109 if iso == "MLT"

keep currency xrat year
rename year incwage_refyear
append using ./temp/xrate.dta
save ./temp/xrate.dta, replace

import delimited "./raw data/pwt/pwt_61.csv", clear
destring xrat, replace ignore("na")
gen currency = 19
keep currency xrat year
rename year incwage_refyear
append using ./temp/xrate.dta
save ./temp/xrate.dta, replace

import excel "./raw data/pwt/pwt_56.xls", sheet("PWT56") firstrow clear
rename P cola
replace cola = cola / 100
rename Year incwage_refyear
keep if Country == "U.S.S.R." | Country == "YUGOSLAVIA" | Country == "CZECHOSLOVAKIA" | Country == "MYANMAR"
gen iso = "SUN" if Country == "U.S.S.R."
replace iso = "YUG" if Country == "YUGOSLAVIA"
replace iso = "CSK" if Country == "CZECHOSLOVAKIA"
replace iso = "MMR" if Country == "MYANMAR"
keep iso cola incwage_refyear
append using "./temp/cola.dta"
save ./temp/cola.dta, replace

import excel "./raw data/pwt/pwt_56.xls", sheet("PWT56") firstrow clear
rename XR xrat
rename Year incwage_refyear
keep if Country == "U.S.S.R." | Country == "YUGOSLAVIA" | Country == "CZECHOSLOVAKIA" | Country == "MYANMAR"
gen currency = 50 if Country == "U.S.S.R."
replace currency = 137 if Country == "YUGOSLAVIA"
replace currency = 16 if Country == "CZECHOSLOVAKIA"
replace currency = 76 if Country == "MYANMAR"
drop if currency == 16 & incwage_refyear >= 1980
drop if currency == 50 & incwage_refyear >= 1990
keep currency xrat incwage_refyear
append using "./temp/xrate.dta"
save ./temp/xrate.dta, replace

import delimited "./raw data/pwt/manual.csv", clear
append using "./temp/xrate.dta"
save ./temp/xrate.dta, replace

*******************************************************************************
* 1.5 Wage-growth inputs
*******************************************************************************

import delimited "./raw data/cps/logwage.txt", clear
rename v1 logwage_base
rename v2 exp
rename v3 educcat
rename v4 sex
rename v5 year_temp
save ./temp/cpswagefile.dta, replace

import delimited "./raw data/cps/mean_log_wage_by_year.txt", delimiter(space, collapse) varnames(nonames) rowrange(8) clear
keep v1-v2
rename v1 year_temp
rename v2 meanlogwage
gen norm = meanlogwage if year_temp == 2003
egen norm2 = min(norm)
gen aggwageadj = norm2 - meanlogwage
keep year_temp aggwageadj
save ./temp/cpswagefile_agg.dta, replace

*******************************************************************************
* 1.6 Other public temp files used by later sections
*******************************************************************************

import delimited "./raw data/pwt/pwt_71.csv", clear
destring rgdpch rgdpwok, replace ignore("na")
gen lfpr = rgdpch / rgdpwok
keep if countryisocode == "IND"
keep year lfpr
save ./temp/india_nomgdp.dta, replace

import excel "./raw data/pwt/na_data.xlsx", sheet("Data") firstrow clear
keep if countrycode == "IND"
keep v_gdp pop year
merge 1:1 year using ./temp/india_nomgdp.dta
drop if _merge < 3
drop _merge
gen nomgdppw = v_gdp / (pop * lfpr)
gen base = nomgdppw if year == 1999
egen base2 = max(base)
replace nomgdppw = nomgdppw / base2
drop base base2
rename year incwage_refyear
save ./temp/india_nomgdp.dta, replace

import delimited "./raw data/wdi/WDI_Data.csv", varnames(1) clear
keep if indicatorname == "Agriculture, value added (% of GDP)" | indicatorname == "Employment in agriculture (% of total employment)"
keep countrycode indicatorname v30 v49-v51
replace indicatorname = "agshare_nom" if indicatorname == "Agriculture, value added (% of GDP)"
replace indicatorname = "empshare_wdi" if indicatorname == "Employment in agriculture (% of total employment)"

gen value = v30 if indicatorname == "agshare_nom"
replace value = v50 if indicatorname == "empshare_wdi"
replace value = v49 if indicatorname == "empshare_wdi" & missing(value)
replace value = v51 if indicatorname == "empshare_wdi" & missing(value)

keep countrycode indicatorname value
reshape wide value, i(countrycode) j(indicatorname) string
rename countrycode iso
rename valueagshare_nom agshare_nom
rename valueempshare_wdi empshare_wdi
replace agshare_nom = 1.8 if iso == "USA"
save ./temp/wdi_ag.dta, replace

use "./raw data/caselli2005/handbookdata.dta", clear
keep iso ya ynona lashare y
merge 1:1 iso using ./temp/wdi_ag.dta
keep if _merge == 3
drop _merge

gen ratio_ppp_nom_a = ya / (agshare_nom / 100 * y) * lashare / 100
gen ratiotemp = ratio_ppp_nom_a if iso == "USA"
egen ratio_ppp_nom_usa = min(ratiotemp)
replace ratio_ppp_nom_a = ratio_ppp_nom_a / ratio_ppp_nom_usa
drop ratiotemp ratio_ppp_nom_usa

gen yatemp = ya if iso == "USA"
egen yatemp2 = min(yatemp)
replace ya = yatemp2 / ya

keep iso ratio_ppp_nom_a ya lashare empshare_wdi
save ./temp/caselli.dta, replace

use "./raw data/barro lee/BL2013_MF_v2.0.dta", clear
keep if agefrom == 25 & ageto == 999 & sex == "MF"
keep if year == 2005
rename WBcode iso
keep iso l*
save ./temp/impsub.dta, replace

di as text "Created public temp files in `todd'/temp"
