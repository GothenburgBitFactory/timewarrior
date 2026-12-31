set -x

sudo gem install asciidoctor

python3 -m venv "${HOME}/.venv"
source "${HOME}/.venv/bin/activate"
pip install --upgrade pip
pip install python-dateutil

git clean -dfx
git submodule init
git submodule update
cmake -DCMAKE_BUILD_TYPE=debug .
make -j2
make install

pushd test || exit
make
./run_all -v
set +x
grep 'not ok' all.log
./problems
EXIT_CODE=$?
echo "timew $( timew --version )"
asciidoctor --version
python3 --version
cmake --version
clang --version
exit ${EXIT_CODE}
