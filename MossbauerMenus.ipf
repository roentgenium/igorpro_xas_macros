#pragma TextEncoding = "UTF-8"
#pragma rtGlobals=3
#pragma version=0.1

Menu "Mossbauer"
	Submenu "Load Mossbauer result files"
		"Load .txt file",/Q, LoadMossbauerFile()
		"Load .txt files",/Q, LoadMossbauerFolder()
	End
End
