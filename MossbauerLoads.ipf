#pragma TextEncoding = "UTF-8"
#pragma rtGlobals=3
#pragma version=0.1

// MossbauerLoads: Igor Procedure for loading Mossbauer fitting-result text files
// Last Update: 2026-12-18
// (Style reference: XRDLoads.ipf)
//
// File format (space/tab separated, no header):
//   col 1        : Velocity
//   col 2        : Experimental spectrum
//   col 3        : Background spectrum
//   col 4 ...    : Components (any number, >= 0)
//   col N-1      : Fitting result (sum)
//   col N        : Residual
//
// Wave names (<base> = file name without extension, cleaned for Igor):
//   vel_<base>, exp_<base>, bg_<base>, comp1_<base>, comp2_<base>, ...,
//   fit_<base>, res_<base>
//
// After loading, everything except the residual is plotted.

Constant kMossMaxNameLen = 31	// Wave name length limit (can be raised for Igor 8 or later)
Constant kMossMinCols = 5		// velocity, exp, bg, fit, residual

// ---------------------------------------------------------------
// Load a single file (file dialog)
// ---------------------------------------------------------------
Function LoadMossbauerFile()
	String base = LoadMossbauerTxt("", "", 1)
	return 0
End

// ---------------------------------------------------------------
// Load all .txt files in a folder
// ---------------------------------------------------------------
Function LoadMossbauerFolder()
	NewPath/O/Q/M="Select the folder containing your Mossbauer .txt files" mossPath
	if (V_flag != 0)
		return 0	// cancelled
	endif

	String files = IndexedFile(mossPath, -1, ".txt") + IndexedFile(mossPath, -1, ".dat")
	files = SortList(files, ";", 16)
	Variable i, n = ItemsInList(files)
	String f, base
	for (i = 0; i < n; i += 1)
		f = StringFromList(i, files)
		base = LoadMossbauerTxt("mossPath", f, 1)
	endfor
	return 0
End

// ---------------------------------------------------------------
// Core: load one file, name the waves, and plot
//   pathName : Igor symbolic path name ("" if fileName is a full path or for dialog)
//   fileName : "" -> show file dialog
//   doPlot   : 1 -> create graph
// Returns the base name used for the waves ("" on failure)
// ---------------------------------------------------------------
Function/S LoadMossbauerTxt(pathName, fileName, doPlot)
	String pathName, fileName
	Variable doPlot

	// Resolve the full path of the file
	Variable refNum
	String fullPath = ""
	if (strlen(pathName) > 0)
		PathInfo $pathName
		if (V_flag == 0)
			return ""
		endif
		fullPath = S_path + fileName
	elseif (strlen(fileName) > 0)
		fullPath = fileName
	else
		Open/D/R/M="Select a Mossbauer data file (.txt / .dat)" refNum
		fullPath = S_fileName
	endif
	if (strlen(fullPath) == 0)
		return ""	// cancelled
	endif

	// Skip any header lines: find the first line that starts with numeric columns
	Variable firstLine = FindMossDataStart(fullPath)
	if (firstLine < 0)
		Printf "Skipped %s: no numeric data lines found\r", fullPath
		return ""
	endif

	// /D: double precision (intensities have 6 digits + decimals)
	LoadWave/Q/G/D/O/N=mossTmp/L={0, firstLine, 0, 0, 0} fullPath
	if (V_flag == 0)
		return ""	// cancelled or nothing loaded
	endif

	Variable nCol = V_flag
	String tmpNames = S_waveNames
	String srcFile = S_fileName

	Variable i
	if (nCol < kMossMinCols)
		Printf "Skipped %s: %d columns (>= %d required)\r", srcFile, nCol, kMossMinCols
		for (i = 0; i < nCol; i += 1)
			KillWaves/Z $StringFromList(i, tmpNames)
		endfor
		return ""
	endif

	String base = CleanupName(ParseFilePath(3, srcFile, ":", 0, 0), 0)

	// Column layout (0-based): 0 vel, 1 exp, 2 bg, 3..nCol-3 components, nCol-2 fit, nCol-1 residual
	String nVel = MossWaveName("vel", base)
	String nExp = MossWaveName("exp", base)
	String nBg  = MossWaveName("bg", base)
	String nFit = MossWaveName("fit", base)
	String nRes = MossWaveName("res", base)

	RenameMossWave(StringFromList(0, tmpNames), nVel)
	RenameMossWave(StringFromList(1, tmpNames), nExp)
	RenameMossWave(StringFromList(2, tmpNames), nBg)
	RenameMossWave(StringFromList(nCol - 2, tmpNames), nFit)
	RenameMossWave(StringFromList(nCol - 1, tmpNames), nRes)

	String compList = "", nComp
	for (i = 3; i <= nCol - 3; i += 1)
		nComp = MossWaveName("comp" + num2istr(i - 2), base)
		RenameMossWave(StringFromList(i, tmpNames), nComp)
		compList = AddListItem(nComp, compList, ";", Inf)
	endfor

	Printf "Loaded %s: %d points, %d component(s)\r", srcFile, numpnts($nVel), ItemsInList(compList)

	if (doPlot)
		PlotMossbauer(base, nVel, nExp, nBg, nFit, compList)
	endif

	return base
End

// ---------------------------------------------------------------
// Plot everything except the residual
//   experiment : black markers, background : gray dashed, fit : red thick line
//   components : colorblind-friendly palette (cycled), lines
// ---------------------------------------------------------------
Function PlotMossbauer(base, nVel, nExp, nBg, nFit, compList)
	String base, nVel, nExp, nBg, nFit, compList

	Wave velW = $nVel
	Wave expW = $nExp
	Wave bgW  = $nBg
	Wave fitW = $nFit

	String gName = CleanupName("g_" + base, 0)
	DoWindow/K $gName

	// Drawing order: background -> components -> fit -> experiment (on top)
	Display/K=1/N=$gName bgW vs velW

	Variable i, nComp = ItemsInList(compList)
	for (i = 0; i < nComp; i += 1)
		Wave cW = $StringFromList(i, compList)
		AppendToGraph cW vs velW
	endfor
	AppendToGraph fitW vs velW
	AppendToGraph expW vs velW

	DoWindow/T $gName, base

	// Background: gray dashed
	ModifyGraph lsize($nBg)=1.5, lstyle($nBg)=3, rgb($nBg)=(34952,34952,34952)

	// Components: palette, solid lines
	Variable cr, cg, cb
	String cName
	for (i = 0; i < nComp; i += 1)
		cName = StringFromList(i, compList)
		GetMossCompColor(i, cr, cg, cb)
		ModifyGraph lsize($cName)=1.5, rgb($cName)=(cr, cg, cb)
	endfor

	// Fit: red thick line
	ModifyGraph lsize($nFit)=2, rgb($nFit)=(65535,0,0)

	// Experiment: black filled circles
	ModifyGraph mode($nExp)=3, marker($nExp)=19, msize($nExp)=2, rgb($nExp)=(0,0,0)

	// Axes
	ModifyGraph tick=2, mirror=1, standoff=0
	Label left "Intensity (counts)"
	Label bottom "Velocity (mm/s)"

	// Legend
	String leg = "\\s(" + nExp + ") Experiment"
	leg += "\r\\s(" + nFit + ") Fit"
	leg += "\r\\s(" + nBg + ") Background"
	for (i = 0; i < nComp; i += 1)
		leg += "\r\\s(" + StringFromList(i, compList) + ") Component " + num2istr(i + 1)
	endfor
	Legend/C/N=leg0/F=0/A=RB leg

	return 0
End

// ---------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------

// Returns the 0-based index of the first line whose first columns are numbers (-1 if none)
Function FindMossDataStart(fullPath)
	String fullPath

	Variable refNum, lineNo = 0, result = -1
	Open/R/Z refNum as fullPath
	if (V_flag != 0)
		return -1
	endif

	String line
	do
		FReadLine refNum, line
		if (strlen(line) == 0)
			break	// EOF
		endif
		if (IsMossDataLine(line))
			result = lineNo
			break
		endif
		lineNo += 1
	while (lineNo < 1000)

	Close refNum
	return result
End

// 1 if the line has >= kMossMinCols numeric tokens at its start
Function IsMossDataLine(line)
	String line

	line = ReplaceString("\t", line, " ")
	line = ReplaceString(",", line, " ")
	line = ReplaceString("\r", line, " ")
	line = ReplaceString("\n", line, " ")
	do
		if (strsearch(line, "  ", 0) < 0)
			break
		endif
		line = ReplaceString("  ", line, " ")
	while (1)
	line = TrimString(line)

	if (ItemsInList(line, " ") < kMossMinCols)
		return 0
	endif
	Variable i
	for (i = 0; i < kMossMinCols; i += 1)
		if (numtype(str2num(StringFromList(i, line, " "))) != 0)
			return 0
		endif
	endfor
	return 1
End

// prefix + "_" + base, truncated so the total length fits in kMossMaxNameLen
Function/S MossWaveName(prefix, base)
	String prefix, base
	Variable room = kMossMaxNameLen - strlen(prefix) - 1
	return CleanupName(prefix + "_" + base[0, room - 1], 0)
End

// Rename (overwrite if existing) and delete the temporary wave
Function RenameMossWave(srcName, dstName)
	String srcName, dstName
	Duplicate/O $srcName, $dstName
	KillWaves/Z $srcName
	return 0
End

// Component color palette (Okabe-Ito based, avoids black/red/gray used above)
Function GetMossCompColor(idx, r, g, b)
	Variable idx
	Variable &r, &g, &b

	switch (mod(idx, 5))
		case 0:	// bluish green
			r = 0; g = 40606; b = 29555
			break
		case 1:	// blue
			r = 0; g = 29298; b = 45746
			break
		case 2:	// reddish purple
			r = 52428; g = 31097; b = 42919
			break
		case 3:	// sky blue
			r = 22102; g = 46260; b = 59881
			break
		default:	// brown
			r = 39321; g = 26214; b = 13107
			break
	endswitch
	return 0
End
