version 18.5
capture log close
clear all
set more off
set varabbrev off

/*
Reconstruct the Mexico row in Hendricks and Schoellman (QJE 2018), Table II,
from the exact public MMP/LAMP analysis file created by the MMP/LAMP block in
Data/Todd/nis.do.

This script can live outside the data folder. It assumes that the
SectorAccounting data stay in Dropbox and that Data/Todd/temp/mmp_lamp.dta
already exists there.

Outputs:
  Data/Todd/output/mexico_table2_overall.csv
  Data/Todd/output/mexico_sector_wage_gains.csv
  Data/Todd/output/mexico_sector_wage_gains_stayers.csv

Sector split:
  oldagdum = 1 if occGroupLastHomeJob == "Ag"
  oldagdum = 0 otherwise
So the agriculture/non-agriculture split is by the premigration home job.
The stayers-only split further restricts to oldagdum == newagdum.
*/

local sectoraccounting "/Users/akos/Library/CloudStorage/Dropbox/AkosBertRichard/SectorAccounting"
capture confirm file "`sectoraccounting'/Data/Todd/temp/mmp_lamp.dta"
if _rc {
	local sectoraccounting "/Users/akos/Dropbox/AkosBertRichard/SectorAccounting"
}
local todd "`sectoraccounting'/Data/Todd"
capture confirm file "`todd'/temp/mmp_lamp.dta"
if _rc {
	di as error "Could not locate `todd'/temp/mmp_lamp.dta."
	di as error "Run the MMP/LAMP block in Data/Todd/nis.do first."
	exit 601
}

cd "`todd'"
use "./temp/mmp_lamp.dta", clear

keep if iso == "MEX"

local wt
capture confirm variable weight
if !_rc {
	local wt [aw=weight]
}

preserve
	collapse (mean) loggdp2005 meanpre = oldlogwage meanpost = newlogwage meandiff = diff ///
		(count) num = diff `wt'
	gen sample = "Mexican MP"
	gen gdpgap = exp(loggdp2005)
	gen hc_share = 1 - meandiff / loggdp2005
	replace meanpre = exp(meanpre)
	replace meanpost = exp(meanpost)
	replace meandiff = exp(meandiff)
	keep sample meanpre meanpost meandiff gdpgap hc_share num
	export delimited sample meanpre meanpost meandiff gdpgap hc_share num ///
		using "./output/mexico_table2_overall.csv", replace
	list sample num meanpre meanpost meandiff gdpgap hc_share, noobs abbreviate(20)
restore

gen hc_share = 1 - diff / loggdp2005

preserve
	collapse (mean) loggdp2005 meanpre = oldlogwage meanpost = newlogwage meandiff = diff ///
		gdpgap = gdp2005 hc_share (count) num = diff `wt', by(oldagdum)

	gen sector = "Agriculture" if oldagdum == 1
	replace sector = "Non-agriculture" if oldagdum == 0

	quietly summarize num
	gen sample_share = num / r(sum)

	replace meanpre = exp(meanpre)
	replace meanpost = exp(meanpost)
	replace meandiff = exp(meandiff)

	keep sector meanpre meanpost meandiff gdpgap hc_share num sample_share oldagdum
	sort oldagdum

	export delimited sector meanpre meanpost meandiff gdpgap hc_share num sample_share oldagdum ///
		using "./output/mexico_sector_wage_gains.csv", replace
	list sector num meanpre meanpost meandiff gdpgap hc_share sample_share, noobs abbreviate(20)
restore

preserve
	keep if oldagdum == newagdum

	collapse (mean) loggdp2005 meanpre = oldlogwage meanpost = newlogwage meandiff = diff ///
		gdpgap = gdp2005 hc_share (count) num = diff `wt', by(oldagdum)

	gen sector = "Agriculture" if oldagdum == 1
	replace sector = "Non-agriculture" if oldagdum == 0

	quietly summarize num
	gen sample_share = num / r(sum)

	replace meanpre = exp(meanpre)
	replace meanpost = exp(meanpost)
	replace meandiff = exp(meandiff)

	keep sector meanpre meanpost meandiff gdpgap hc_share num sample_share oldagdum
	sort oldagdum

	export delimited sector meanpre meanpost meandiff gdpgap hc_share num sample_share oldagdum ///
		using "./output/mexico_sector_wage_gains_stayers.csv", replace
	list sector num meanpre meanpost meandiff gdpgap hc_share sample_share, noobs abbreviate(20)
restore
