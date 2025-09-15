#!/bin/bash
# ======================================================
# 🔥 CLOUD BUG BOUNTY SCANNER v1 🔥
# Lightweight, Multi-tool, Human-readable PDF reports
# ======================================================

echo -e "\e[0;31m"
echo "╔════════════════════════════════════╗"
echo "║  🔥 CLOUD BUG BOUNTY SCANNER v1 🔥  ║"
echo "╚════════════════════════════════════╝"
echo -e "\e[0m"

TOOLS_DIR="$HOME/bugbounty_tools"
mkdir -p $TOOLS_DIR

# -------- INSTALL DEPENDENCIES --------
echo "[*] Installing Linux dependencies..."
sudo apt update && sudo apt install -y git python3-pip nmap curl wget

echo "[*] Installing Python modules..."
pip3 install --user fpdf2 requests beautifulsoup4 colorama python-nmap weasyprint matplotlib termcolor

# -------- CLONE TOOLS --------
echo "[*] Cloning lightweight tools..."
cd $TOOLS_DIR

# Only clone if not already present
[ ! -d XSStrike ] && git clone https://github.com/s0md3v/XSStrike.git
[ ! -d sqlmap ] && git clone https://github.com/sqlmapproject/sqlmap.git
[ ! -d dirsearch ] && git clone https://github.com/maurosoria/dirsearch.git
[ ! -d Sublist3r ] && git clone https://github.com/aboul3la/Sublist3r.git

# -------- DOWNLOAD LIGHTWORDLIST --------
mkdir -p $TOOLS_DIR/SecLists
[ ! -f $TOOLS_DIR/SecLists/common.txt ] && \
wget -q https://raw.githubusercontent.com/danielmiessler/SecLists/master/Discovery/Web-Content/common.txt -O $TOOLS_DIR/SecLists/common.txt

# -------- TARGET INPUT --------
read -p "Enter target URL (https://example.com): " TARGET
read -p "Enter session cookie (optional): " COOKIE

RESULTS="$HOME/bugbounty_scan_$(date +%Y%m%d_%H%M%S)"
mkdir -p $RESULTS
echo "[*] Scan results will be saved in $RESULTS"

DOMAIN=$(echo $TARGET | awk -F/ '{print $3}')

# -------- SUBDOMAIN ENUMERATION --------
echo "[*] Running Sublist3r..."
python3 $TOOLS_DIR/Sublist3r/sublist3r.py -d $DOMAIN -o $RESULTS/subdomains.txt

# -------- PORT & SERVICE SCAN --------
echo "[*] Running Nmap scan..."
nmap -sV --script vuln $DOMAIN -oN $RESULTS/nmap_scan.txt

# -------- XSS SCAN --------
echo "[*] Running XSStrike..."
python3 $TOOLS_DIR/XSStrike/xsstrike.py -u $TARGET -o $RESULTS/xsstrike.txt --blind

# -------- SQL INJECTION --------
echo "[*] Running SQLmap..."
if [ -z "$COOKIE" ]; then
    python3 $TOOLS_DIR/sqlmap/sqlmap.py -u "$TARGET?id=1" --batch --level=2 --risk=1 --threads=1 -o $RESULTS/sqlmap.txt
else
    python3 $TOOLS_DIR/sqlmap/sqlmap.py -u "$TARGET?id=1" --cookie="$COOKIE" --batch --level=2 --risk=1 --threads=1 -o $RESULTS/sqlmap.txt
fi

# -------- DIRECTORY DISCOVERY --------
echo "[*] Running Dirsearch..."
python3 $TOOLS_DIR/dirsearch/dirsearch.py -u $TARGET -e php,html,js,txt -w $TOOLS_DIR/SecLists/common.txt -o $RESULTS/dirsearch.txt

# -------- HEADER FUZZING --------
HEADERS=("Authorization" "X-Forwarded-For" "User-Agent")
ENDPOINTS=("admin" "api" "login" "dashboard" "config")

echo "[*] Fuzzing headers..."
> $RESULTS/header_api_fuzz.txt
for h in "${HEADERS[@]}"; do
    for e in "${ENDPOINTS[@]}"; do
        STATUS=$(curl -s -o /dev/null -w "%{http_code}" -H "$h: test" "$TARGET/$e")
        echo "$h -> $e : $STATUS" >> $RESULTS/header_api_fuzz.txt
    done
done

# -------- TOP VULNERABILITIES --------
PRIORITY_FILE="$RESULTS/top_vulnerabilities.txt"
> $PRIORITY_FILE
FILES="sqlmap.txt xsstrike.txt dirsearch.txt header_api_fuzz.txt nmap_scan.txt"
for file in $FILES; do
    grep -iE "critical|high|vulnerable|sql|xss|cmd|rce|admin|auth" "$RESULTS/$file" >> $PRIORITY_FILE
done
head -n 20 $PRIORITY_FILE > $RESULTS/top5_vulns.txt

# -------- PDF REPORT --------
REPORT_HTML="$RESULTS/report.html"
REPORT_PDF="$RESULTS/BugBounty_Report.pdf"

echo "<h1>Bug Bounty Report</h1>" > $REPORT_HTML
echo "<h2>Target: $TARGET</h2>" >> $REPORT_HTML
echo "<h3>Top 5 Vulnerabilities</h3><pre>$(cat $RESULTS/top5_vulns.txt)</pre>" >> $REPORT_HTML

for file in $FILES; do
    echo "<h4>$file</h4><pre>$(cat $RESULTS/$file)</pre>" >> $REPORT_HTML
done

weasyprint $REPORT_HTML $REPORT_PDF
echo "[*] PDF report ready: $REPORT_PDF"

echo "[*] Scan complete! All results are in $RESULTS folder."
